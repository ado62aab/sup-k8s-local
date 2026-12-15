#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

context=rancher-desktop
namespace=slp-local
kube=(kubectl --context "$context" --namespace "$namespace")
flux_kube=(kubectl --context "$context" --namespace flux-system)

create_namespace() {
  "${kube[@]}" create namespace "$namespace" --dry-run=client -o yaml |
    "${kube[@]}" apply --server-side -f -
}

register_metaphactory() {
  local username token auth
  read -r -p 'Docker-Hub-Benutzer für metaphactory: ' username
  read -r -s -p 'Docker-Hub-Passwort oder Token: ' token
  printf '\n' >&2
  if [[ -z "$username" || -z "$token" ]]; then
    printf '%s\n' 'Benutzername und Passwort oder Token werden benötigt.' >&2
    return 1
  fi
  auth="$(printf '%s:%s' "$username" "$token" | base64 | tr -d '\n')"
  unset token
  create_namespace
  printf '{"auths":{"https://index.docker.io/v1/":{"auth":"%s"}}}' "$auth" |
    "${kube[@]}" create secret generic metaphactory-regcred \
      --type=kubernetes.io/dockerconfigjson --from-file=.dockerconfigjson=/dev/stdin \
      --dry-run=client -o yaml |
    "${kube[@]}" apply --server-side -f -
}

require_secret() {
  local name="$1" message="$2"
  if [[ -z "$("${kube[@]}" get secret "$name" --ignore-not-found -o name)" ]]; then
    printf '%s\n' "$message" >&2
    return 1
  fi
}

prepare_graphdb_license() {
  local license_file="${GRAPHDB_LICENSE_FILE:-.secrets/graphdb.license}"
  if [[ -s "$license_file" ]]; then
    "${kube[@]}" create secret generic graphdb-license \
      --from-file="graphdb.license=$license_file" --dry-run=client -o yaml |
      "${kube[@]}" apply --server-side -f -
  fi
  require_secret graphdb-license "GraphDB benötigt eine Lizenzdatei unter $license_file."
}

prepare_metaphactory_secrets() {
  require_secret metaphactory-regcred 'Docker-Hub-Zugriff fehlt. Zuerst ./local.sh registry ausführen.'
  # The upstream StatefulSet requires these keys even when GraphDB uses no authentication.
  "${kube[@]}" create secret generic metaphactory-repository \
    --from-literal=repository.username= --from-literal=repository.password= \
    --dry-run=client -o yaml |
    "${kube[@]}" apply --server-side -f -
}

reconcile_gitops() {
  local resource="$1" request
  request="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  "${flux_kube[@]}" annotate --overwrite "$resource" "reconcile.fluxcd.io/requestedAt=$request"
  "${flux_kube[@]}" wait "$resource" \
    --for="jsonpath={.status.lastHandledReconcileAt}=$request" --timeout=6m
  "${flux_kube[@]}" wait "$resource" --for=condition=Ready --timeout=6m
}

apply_git_server() {
  local git_dir="$1" owners uid gid
  owners="$(rdctl shell -- stat -c '%u %g' "$git_dir")"
  read -r uid gid <<< "$owners"
  git_dir="$(printf '%s' "$git_dir" | sed "s/'/''/g")"

  "${flux_kube[@]}" patch --local -f gitops/git-deployment.yaml --type=merge -o yaml --patch "
spec:
  template:
    spec:
      securityContext:
        runAsUser: $uid
        runAsGroup: $gid
      volumes:
        - name: repository
          hostPath:
            path: '$git_dir'
            type: Directory" | "${flux_kube[@]}" apply --server-side -f -
}

case "${1:-up}" in
  bootstrap)
    if ! git_dir="$(git rev-parse --absolute-git-dir)"; then
      printf '%s\n' 'Für den Bootstrap muss Git auf dem Mac installiert und das Repo ausgecheckt sein.' >&2
      exit 1
    fi
    create_namespace
    prepare_graphdb_license
    prepare_metaphactory_secrets
    docker --context "$context" build --tag slp-local/git-http:2 gitops/git-http
    apply_git_server "$git_dir"
    "${flux_kube[@]}" apply --server-side -k gitops
    "${flux_kube[@]}" rollout status deployment/slp-local-git --timeout=2m
    reconcile_gitops gitrepository/slp-k8s-local
    reconcile_gitops kustomization/slp-k8s-local
    ;;
  up)
    create_namespace
    prepare_graphdb_license
    prepare_metaphactory_secrets
    reconcile_gitops gitrepository/slp-k8s-local
    reconcile_gitops kustomization/slp-k8s-local
    "${kube[@]}" get helmreleases,pods,services,pvc
    ;;
  graphdb)
    create_namespace
    prepare_graphdb_license
    "${kube[@]}" annotate --overwrite helmrelease/graphdb \
      "reconcile.fluxcd.io/requestedAt=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    ;;
  registry)
    register_metaphactory
    ;;
  status)
    "${flux_kube[@]}" get gitrepositories,kustomizations
    "${kube[@]}" get helmrepositories,helmreleases,pods,services,pvc
    ;;
  *)
    printf '%s\n' 'Verwendung: ./local.sh [up|bootstrap|graphdb|registry|status]' >&2
    exit 2
    ;;
esac
