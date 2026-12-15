# metaphactory und GraphDB auf Rancher Desktop

Die Umgebung verwendet Rancher Desktop mit Kubernetes und Moby. Die Anwendungen laufen im Namespace `slp-local` im Kontext `rancher-desktop`. Für die Befehle auf dem Mac sind keine Adminrechte erforderlich. Die Installation der Flux-Controller benötigt Adminrechte **im lokalen Kubernetes-Cluster**.

| Anwendung | Hersteller-Chart | Image | Persistenz |
| --- | --- | --- | --- |
| GraphDB | [Ontotext / Graphwise](https://github.com/Ontotext-AD/graphdb-helm) 12.7.3 | `ontotext/graphdb:11.5.3` | 8 GiB für GraphDB-Daten |
| metaphactory | [metaphacts](https://github.com/metaphacts/metaphactory-kubernetes-helm-charts) 1.13.0 | `metaphacts/metaphactory:6.1.0` | Je 1 GiB für `/runtime-data`, `/apps` und `/storage` |

Jedes Chart erzeugt ein StatefulSet mit einem Anwendungs-Pod und Init-Containern. Die PVCs verwenden Rancher Desktops StorageClass `local-path` und bleiben bei Pod-Neustarts erhalten. Beim Löschen der PVCs oder Zurücksetzen von Rancher Desktop können Daten verloren gehen.

## Start auf einem neuen Rancher-Desktop-Cluster

1. Installiere mit der [Flux CLI](https://fluxcd.io/flux/installation/) die Source- und Helm-Controller. Verwendet wurde Flux 2.10.2.

   ```sh
   flux install --context rancher-desktop --components=source-controller,helm-controller
   ```

2. Lege eine für deinen Einsatz gültige GraphDB-Lizenz als `.secrets/graphdb.license` ab. Alternativ kannst du mit `GRAPHDB_LICENSE_FILE` den Pfad zur Datei übergeben. [GraphDB-Lizenz beziehen und einrichten](https://graphdb.ontotext.com/documentation/11.5/set-up-your-license.html)
3. Führe `./local.sh registry` aus. Gib im Terminal den Benutzernamen und das von metaphacts erhaltene Passwort oder Token ein. Die Eingabe bleibt verdeckt und das Skript legt das Image-Pull-Secret im Cluster an. [metaphactory-Registry-Zugang](https://github.com/metaphacts/metaphactory-kubernetes-helm-charts#preparation)
4. Führe `./local.sh up` aus. Das Skript richtet die Secrets ein, wendet die Kustomize-Manifeste an und wartet auf die Flux-Releases. Flux lädt die Charts und führt die Installation aus. Der GraphDB-Chart-Job legt die drei Repositories an. Ein Helm-Test prüft sie per SPARQL, bevor Flux metaphactory installiert.

`./local.sh graphdb` wendet nur die GraphDB-Manifeste an. `./local.sh status` zeigt den Zustand der Quellen, Releases, Pods und Volumes.

## Anwendungen im Browser öffnen

Die Kubernetes-Services sind vom Mac über lokale Port-Forwards erreichbar. Starte die Befehle in **zwei Terminals** und lass sie geöffnet.

```sh
kubectl --context rancher-desktop -n slp-local port-forward service/metaphactory 8080:80
```

Öffne [metaphactory](http://localhost:8080) mit dem lokalen Standardzugang `admin` / `admin`.

```sh
kubectl --context rancher-desktop -n slp-local port-forward service/graphdb 7200:7200
```

Öffne die [GraphDB Workbench](http://localhost:7200). GraphDB verwendet in dieser Umgebung keine Anwendungs-Authentifizierung.

Nach einem Pod-Neustart kann `kubectl port-forward` enden. Starte den jeweiligen Befehl erneut, falls der Browser keine Verbindung herstellen kann. Alternativ kannst du beide Services in Rancher Desktop unter [Port Forwarding](https://docs.rancherdesktop.io/ui/port-forwarding/) auf die gleichen lokalen Ports weiterleiten.

## Konfiguration und Flux

- [GraphDB HelmRelease und HelmRepository](k8s/graphdb/helm.yaml) und [GraphDB Values](k8s/graphdb/values.yaml)
- [metaphactory HelmRelease und HelmRepository](k8s/metaphactory/helm.yaml) und [metaphactory Values](k8s/metaphactory/values.yaml)
- [Gemeinsamer Kustomize-Einstiegspunkt](k8s/kustomization.yaml)

metaphactory verwendet den internen Service `http://graphdb:7200`.

| ID in metaphactory | GraphDB-Repository |
| --- | --- |
| `default` | `metaphactory` |
| `assets` | `assets` |
| `tests` | `tests` |

Die GraphDB-Repositorydefinitionen liegen in [k8s/graphdb/repositories](k8s/graphdb/repositories). Der Helm-Job legt fehlende Repositories an. Änderungen an bestehenden Repositories nimmst du über GraphDB vor. Über den SPARQL-Editor von metaphactory kannst du das Standard-Repository mit `ASK {}` prüfen. Erwartet wird `true`.

Wende Änderungen mit `./local.sh up` an. Sobald die Secrets vorhanden sind, kannst du die Manifeste auch direkt anwenden.

```sh
kubectl --context rancher-desktop apply --server-side -k k8s
```

Wenn du nur die Verbindungs-Konfiguration von metaphactory änderst, starte nach der Flux-Reconciliation dessen StatefulSet neu, damit der Prozess die ConfigMap erneut einliest.

```sh
kubectl --context rancher-desktop -n slp-local rollout restart statefulset/metaphactory
kubectl --context rancher-desktop -n slp-local rollout status statefulset/metaphactory
```

Für den GitOps-Workflow kannst du später ein vom Cluster erreichbares Git-Repository anbinden. Ergänze dafür den Flux Kustomize Controller und richte eine Flux-`Kustomization` mit `spec.path: ./k8s` ein. Die lokalen Secrets bleiben im Namespace `slp-local`. [Flux HelmRelease](https://fluxcd.io/flux/components/helm/helmreleases/) · [Flux Kustomization](https://fluxcd.io/flux/components/kustomize/kustomizations/)
