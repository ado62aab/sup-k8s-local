# sup-k8s-local – metaphactory und GraphDB lokal starten

Dieses Setup ist für macOS mit Rancher Desktop gedacht. Flux installiert die offiziellen Helm-Charts im Namespace `slp-local`. Rancher Desktops Traefik leitet die Browser-Anfragen an die beiden Anwendungen weiter.

## Voraussetzungen

| Werkzeug | Installation und Einrichtung |
| --- | --- |
| Git | Installiere [Git für macOS](https://git-scm.com/install/mac), zum Beispiel über die Apple Command Line Tools mit `xcode-select --install` oder über ein eingerichtetes Homebrew mit `brew install git`. Richte für Commits `user.name` und `user.email` ein. Auf einem verwalteten Mac kannst du Git über den freigegebenen Installationsweg beziehen. |
| Rancher Desktop | Installiere [Rancher Desktop](https://docs.rancherdesktop.io/getting-started/installation/). Aktiviere Kubernetes und Traefik und wähle **dockerd (moby)** als Container-Engine. Für die Flux-Installation brauchst du Adminrechte im lokalen Kubernetes-Cluster. |
| kubectl und Helm | Rancher Desktop liefert beide im CLI-Verzeichnis `~/.rd/bin` mit. Aktiviere in Rancher Desktop die automatische PATH-Verwaltung oder füge das Verzeichnis deinem `PATH` hinzu. Falls du Helm separat installieren möchtest, verwende `brew install helm` oder die [Helm-Binärdatei](https://helm.sh/docs/intro/install/). Die lokale Helm-CLI dient hier zur Diagnose. Flux installiert die Charts im Cluster. |
| Flux CLI | Installiere die CLI mit `brew install fluxcd/tap/flux` oder lade die passende [macOS-Binärdatei](https://github.com/fluxcd/flux2/releases/tag/v2.10.2) für Apple Silicon (`darwin_arm64`) bzw. Intel (`darwin_amd64`) herunter. Entpacke `flux` in ein Verzeichnis in deinem `PATH`, zum Beispiel `~/.local/bin`. Das Setup wurde mit Flux 2.10.2 getestet. |

Prüfe die Werkzeuge und den Cluster, bevor du fortfährst.

```sh
export PATH="$HOME/.rd/bin:$HOME/.local/bin:$PATH"
git --version
git config --get user.name
git config --get user.email
docker --context rancher-desktop info --format '{{.ServerVersion}}'
helm version --short
flux version --client
kubectl --context rancher-desktop get nodes
kubectl --context rancher-desktop get ingressclass traefik
```

Der Rancher-Desktop-Knoten sollte `Ready` sein. Die IngressClass `traefik` sollte den Controller `traefik.io/ingress-controller` anzeigen.

Falls die Git-Identität fehlt, trag deinen Namen und deine Firmen-E-Mail ein.

```sh
git config --global user.name 'Vorname Nachname'
git config --global user.email 'name@firma.example'
```

## 1. Repo auschecken

Klone den Branch `main` in einen Ordner unter deinem Home-Verzeichnis, den die Rancher-Desktop-VM lesen kann.

```sh
git clone --branch main https://github.com/ado62aab/sup-k8s-local.git slp-k8s-local
cd slp-k8s-local
```

## 2. Secrets einrichten

### GraphDB-Lizenz

Wähle bei Graphwise **Request GraphDB License**. GraphDB 11 benötigt eine gültige Lizenzdatei. [GraphDB-Lizenz beziehen](https://graphwise.ai/components/graphdb/#:~:text=Request%20GraphDB%20License)

Lege die erhaltene Datei im Checkout unter `.secrets/graphdb.license` ab. Ersetze den Beispielpfad unten durch den Pfad zur heruntergeladenen Datei.

```sh
mkdir -p .secrets
chmod 700 .secrets
install -m 600 /pfad/zur/heruntergeladenen-lizenz .secrets/graphdb.license
```

### metaphactory-Registry-Zugang

Beantrage bei metaphacts den Zugang mit der Option **Docker – any graph database**. Du erhältst Zugangsdaten für das private Docker-Hub-Image `metaphacts/metaphactory`. [metaphactory-Zugang beantragen](https://metaphacts.com/get-started) · [Offizielle Anleitung zum Registry-Zugang](https://github.com/metaphacts/metaphactory-kubernetes-helm-charts#preparation)

```sh
./local.sh registry
```

Gib den Benutzernamen und das erhaltene Passwort oder Token im Terminal ein. Die Eingabe des Passworts bleibt verdeckt. Das Skript erstellt `metaphactory-regcred` als Kubernetes-Secret. `.secrets/` ist in Git ausgeschlossen.

## 3. Lokal starten

Installiere beim ersten Start auf einem neuen Rancher-Desktop-Cluster die drei Flux-Controller und starte danach das Projekt.

```sh
flux install --context rancher-desktop \
  --components=source-controller,helm-controller,kustomize-controller

./local.sh bootstrap
```

Der Bootstrap legt die lokalen Kubernetes-Secrets an und registriert die GitHub-Quelle in Flux. Flux liest den Branch [`main`](https://github.com/ado62aab/sup-k8s-local/tree/main) und wendet [`./k8s`](k8s) an. Der GraphDB-Chart-Job legt die Repositories `metaphactory`, `assets` und `tests` an. Ein SPARQL-Test prüft die drei Repositories, bevor Flux metaphactory installiert.

Pushe spätere Konfigurationsänderungen auf GitHub nach `main`. Flux prüft GitHub alle 30 Sekunden. Mit `./local.sh up` kannst du die Synchronisierung sofort anstoßen. `graphdb-license`, `metaphactory-regcred` und `metaphactory-repository` bleiben als Secrets im lokalen Namespace `slp-local`. [Flux-Quelle und Kustomization](gitops/sync.yaml)

## 4. UIs über Traefik öffnen

Wenn Traefik auf dem Mac an Port 80 erreichbar ist, genügen die [Ingress-Regeln](k8s/ingress.yaml).

| UI | URL | Anmeldung |
| --- | --- | --- |
| metaphactory | [http://metaphactory.localhost/](http://metaphactory.localhost/) | `admin` / `admin` |
| GraphDB Workbench | [http://graphdb.localhost/](http://graphdb.localhost/) | Lokaler Zugriff ohne Anmeldung |

Falls Port 80 auf deinem Mac nicht erreichbar ist, leite einmal **Traefiks** HTTP-Port auf einen freien lokalen Port weiter. Lass das Terminal dafür geöffnet.

```sh
kubectl --context rancher-desktop -n kube-system port-forward svc/traefik 8888:80
```

Beide Ingress-Regeln sind dann über [metaphactory.localhost:8888](http://metaphactory.localhost:8888/) und [graphdb.localhost:8888](http://graphdb.localhost:8888/) erreichbar.

## 5. Installation prüfen

### Flux hat den Commit angewendet

```sh
kubectl --context rancher-desktop -n flux-system get gitrepositories,kustomizations
```

Erwartet wird für beide Ressourcen `READY=True`. Die Revision von `GitRepository/slp-k8s-local` und die angewendete Revision von `Kustomization/slp-k8s-local` zeigen denselben Commit `main@sha1:…`.

### Anwendungen, Speicher und Ingress sind bereit

```sh
kubectl --context rancher-desktop -n slp-local get helmreleases,pods,pvc,ingress
```

| Ressource | Erwartete Ausgabe |
| --- | --- |
| HelmReleases `graphdb`, `metaphactory` | `READY=True` |
| Pods `graphdb-0`, `metaphactory-0` | `READY 1/1` und `STATUS Running` |
| PVCs | Vier Claims mit `STATUS Bound` und StorageClass `local-path` |
| Ingress `slp-local` | Klasse `traefik` und Hosts `metaphactory.localhost,graphdb.localhost` |

### metaphactory kann GraphDB abfragen

```sh
kubectl --context rancher-desktop -n slp-local exec statefulset/metaphactory \
  -c metaphactory -- curl --fail --silent --show-error \
  --user admin:admin --get --data-urlencode 'query=ASK {}' \
  --header 'Accept: application/sparql-results+json' http://metaphactory/sparql
```

Erwartet wird eine SPARQL-JSON-Antwort mit `"boolean": true`. Die Abfrage läuft über den metaphactory-Service gegen das GraphDB-Repository `metaphactory`.

Bei einem Pod-Fehler zeigt `kubectl --context rancher-desktop -n slp-local describe pod metaphactory-0` die Kubernetes-Events. Für einen Fehler bei GraphDB verwende denselben Befehl mit `graphdb-0`.

## Konfiguration im Repo

| Komponente | HelmRelease und Quelle | Values |
| --- | --- | --- |
| GraphDB 11.5.3 | [graphdb/helm.yaml](k8s/graphdb/helm.yaml) | [graphdb/values.yaml](k8s/graphdb/values.yaml) |
| metaphactory | [metaphactory/helm.yaml](k8s/metaphactory/helm.yaml) | [metaphactory/values.yaml](k8s/metaphactory/values.yaml) |

metaphactory verwendet den Image-Tag aus der in `metaphactory/helm.yaml` angegebenen Chart-Version.

metaphactory erreicht GraphDB intern unter `http://graphdb:7200`. Die Definitionen der drei GraphDB-Repositories liegen in [k8s/graphdb/repositories](k8s/graphdb/repositories).
