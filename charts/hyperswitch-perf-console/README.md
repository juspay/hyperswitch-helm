# hyperswitch-perf-console

![Version: 0.1.0](https://img.shields.io/badge/Version-0.1.0-informational?style=flat-square) ![Type: application](https://img.shields.io/badge/Type-application-informational?style=flat-square) ![AppVersion: 0.1.0](https://img.shields.io/badge/AppVersion-0.1.0-informational?style=flat-square)

Testbench, the Hyperswitch performance and reliability console. Runs k6 load scenarios and infrastructure fault drills against a Hyperswitch deployment.

## Source Code

* <https://github.com/juspay/hyperswitch/tree/main/loadtest>

Testbench is opt-in. It is a separate release from `hyperswitch-stack`, so install it only where
you want to run load and reliability tests. Load tests send real traffic: point it only at
environments you intend to test, and keep the generator off the nodes that run Hyperswitch.

## Install alongside hyperswitch-stack

```bash
# 1. Hyperswitch, as usual
helm install hypers-v1 hyperswitch/hyperswitch-stack -n hyperswitch

# 2. Build and push the console image (no public image is published yet)
#    From the hyperswitch repository root:
docker build -f loadtest/console/Dockerfile -t <registry>/hyperswitch-perf-console:<tag> .
docker build -f loadtest/worker/Dockerfile -t <registry>/hyperswitch-perf-console-worker:<tag> .

# 3. Generate the admin password hash (type the password, at least 12 characters, then Ctrl-D)
docker run --rm -i <registry>/hyperswitch-perf-console:<tag> node scripts/password.mjs

# 4. Install the console in its own namespace
helm install perf hyperswitch/hyperswitch-perf-console -n hyperswitch-perf --create-namespace \
  --set image.repository=<registry>/hyperswitch-perf-console --set image.tag=<tag> \
  --set hyperswitch.releaseName=hypers-v1 --set hyperswitch.namespace=hyperswitch \
  --set console.origin=http://127.0.0.1:4174 \
  --set-string secrets.adminPasswordHash='scrypt:...' \
  --set-string secrets.routerAdminApiKey=<router admin key>

kubectl port-forward -n hyperswitch-perf svc/perf-hyperswitch-perf-console 4174:4174
```

Service URLs are derived from `hyperswitch.releaseName` and `hyperswitch.namespace`. They seed the
console's configuration on first boot only; afterwards, Settings in the console is the source of
truth and is stored on the data volume.

## What it deploys

- One console pod (never more: it keeps its state in SQLite on the data volume), with a
  PersistentVolumeClaim that is kept on uninstall.
- A Service with the console port (4174) and the Grafana embed port (4176). Embedded Grafana panels
  need their own same-site hostname: set `ingress.grafanaHost`.
- Optional load workers (`workers.enabled`) that enrol with the console and run one TPS shard each.
- Optional fault-drill permissions (`faults.kubernetes.enabled`) to scale target deployments, such as
  the card vault, to zero and back. These need the `Dockerfile.cloud` image, which includes kubectl.
  Cloud database failover drills use cloud identity instead: annotate `serviceAccount`.

## Requirements

- An existing PostgreSQL account with `SELECT` on `payment_intent` for payment reconciliation.
  The chart never creates database roles.
- A Router admin API key, used to create fixture merchants.
- An ingress that allows long-lived server-sent events (idle timeout of at least 90 seconds) and,
  with workers, uploads of up to 2 GB.

## Values

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| admin.username | string | `"admin"` | Console admin username |
| console.affinity | object | `{}` | Affinity |
| console.allowCustomCommands | bool | `false` | Allow scheduled shell-command fault targets. Grants console admins command execution in the pod |
| console.extraEnv | list | `[]` | Extra environment variables |
| console.nodeSelector | object | `{}` | Node selector. Keep the load generator off the nodes that run Hyperswitch |
| console.origin | string | `""` | Public URL of the console, for example `https://perf.example.com`. Defaults to the ingress host. Login is refused when it does not match the browser's origin. |
| console.podAnnotations | object | `{}` | Pod annotations |
| console.podLabels | object | `{}` | Pod labels |
| console.podSecurityContext | object | `{"fsGroup":1000,"runAsGroup":1000,"runAsNonRoot":true,"runAsUser":1000,"seccompProfile":{"type":"RuntimeDefault"}}` | Pod security context. The image runs as user `node` (1000) |
| console.resources | object | `{"limits":{"memory":"8Gi"},"requests":{"cpu":"2","memory":"4Gi"}}` | Pod resources. Size from measured generator CPU and memory; the recorder writes every request |
| console.securityContext | object | `{"allowPrivilegeEscalation":false,"capabilities":{"drop":["ALL"]}}` | Container security context |
| console.tolerations | list | `[]` | Tolerations |
| existingSecret | string | `""` | Name of an existing Secret with the keys below. When set, `secrets` is ignored. Keys: ADMIN_PASSWORD_HASH (required), ROUTER_ADMIN_API_KEY, SUPERPOSITION_TOKEN, PGPASSWORD, GRAFANA_TOKEN, LOADTEST_WORKER_ENROLLMENT_TOKEN (required when workers.enabled). |
| faults.kubernetes.enabled | bool | `false` | Create a Role in each namespace below so the console can scale deployments and delete their pods during an outage drill. Requires the Dockerfile.cloud image. |
| faults.kubernetes.hardOutage | bool | `false` | Allow `outageMode: hard`, which proves pods have stopped by reading each node's kubelet pod list. Grants cluster-wide `get` on `nodes/proxy`, a sensitive permission. Prefer `graceful`. |
| faults.kubernetes.namespaces | list | `[]` | Namespaces whose deployments the console may scale. Defaults to `hyperswitch.namespace` |
| faults.targets | list | `[]` | Fault targets the console may act on. Empty means simulation only. Each entry follows the console's target format; see `loadtest/console/DEPLOYMENT.md`. Example card vault outage: `{id: card-vault, label: Card vault, environment: aws, adapter: kubernetes, serviceType: card-vault, namespace: hyperswitch, deployment: hyperswitch-card-vault, outageMode: graceful}` |
| fullnameOverride | string | `""` | Override the full resource name |
| grafana.url | string | `""` | Grafana URL reachable from the console pod, for example the hyperswitch-monitoring Grafana service |
| grafana.user | string | `""` | Grafana user for auth-proxy mode, instead of a token |
| hyperswitch.database | object | `{"caConfigMap":"","host":"","name":"hyperswitch_db","port":5432,"sslMode":"","user":""}` | Read-only PostgreSQL connection used to reconcile payments. Use an existing account with SELECT on `payment_intent`; this chart never creates database roles. |
| hyperswitch.database.caConfigMap | string | `""` | Optional ConfigMap holding a private CA PEM (key `ca.crt`), mounted for `verify-*` modes |
| hyperswitch.database.host | string | `""` | Defaults to `<releaseName>-postgresql.<namespace>.svc.cluster.local` |
| hyperswitch.database.sslMode | string | `""` | `disable`, `require`, `verify-ca` or `verify-full` |
| hyperswitch.namespace | string | `""` | Namespace of that install. Defaults to this release's namespace |
| hyperswitch.paymentMethodUrl | string | `""` | Payment method service URL (with `/v2`). Defaults to the payment-method-modular router service |
| hyperswitch.releaseName | string | `"hypers-v1"` | Release name of the hyperswitch-stack (or hyperswitch-app) install. Used to derive service URLs |
| hyperswitch.routerUrl | string | `""` | Router URL. Defaults to `http://<releaseName>-hyperswitch-server.<namespace>.svc.cluster.local:80` |
| hyperswitch.superpositionUrl | string | `""` | Superposition URL. Defaults to `http://<releaseName>-superposition.<namespace>.svc.cluster.local:80` |
| image.pullPolicy | string | `"IfNotPresent"` | Image pull policy |
| image.repository | string | `""` | Console image. No public image is published yet: build `loadtest/console/Dockerfile` from the hyperswitch repository and push it to your registry. Kubernetes fault drills need the `loadtest/console/Dockerfile.cloud` variant, which adds kubectl and gcloud. |
| image.tag | string | `""` | Image tag. Defaults to the chart appVersion |
| imagePullSecrets | list | `[]` | Image pull secrets for the console and worker pods |
| ingress.annotations | object | `{}` | Annotations. Live run updates use server-sent events, and workers upload recordings of up to 2 GB: raise proxy timeouts (at least 90s) and body size limits, for example for ingress-nginx: `nginx.ingress.kubernetes.io/proxy-read-timeout: "3600"`, `nginx.ingress.kubernetes.io/proxy-body-size: "2g"` |
| ingress.className | string | `""` | Ingress class |
| ingress.enabled | bool | `false` | Expose the console through an Ingress |
| ingress.grafanaHost | string | `""` | Grafana embed hostname, same-site with `host` (for example `metrics.perf.example.com`). Leave empty to disable embedded Grafana panels. |
| ingress.host | string | `""` | Console hostname |
| ingress.tlsSecretName | string | `""` | TLS secret covering both hosts |
| nameOverride | string | `""` | Override the chart name |
| networkPolicy.enabled | bool | `false` | Restrict console ingress to the ingress controller and workers |
| networkPolicy.ingressControllerNamespaceSelector | object | `{"matchLabels":{"kubernetes.io/metadata.name":"ingress-nginx"}}` | Namespace selector for the ingress controller |
| persistence.accessModes | list | `["ReadWriteOnce"]` | Only one console pod may use the volume |
| persistence.enabled | bool | `true` | Store scenarios, fixtures, runs and recordings on a PersistentVolumeClaim. Without it, everything is lost when the pod restarts. |
| persistence.existingClaim | string | `""` | Use an existing claim instead of creating one |
| persistence.size | string | `"50Gi"` | Volume size |
| persistence.storageClass | string | `""` | Storage class. Every request is recorded, so size from bytes per request x TPS x duration x runs kept |
| secrets.adminPasswordHash | string | `""` | Admin password hash (`scrypt:...`). Generate it with `docker run --rm -i <image> node scripts/password.mjs` and type the password on stdin. |
| secrets.grafanaToken | string | `""` | Grafana Viewer service-account token for embedded panels |
| secrets.pgPassword | string | `""` | Password for `hyperswitch.database.user` |
| secrets.routerAdminApiKey | string | `""` | Router admin API key, used to create fixture merchants |
| secrets.superpositionToken | string | `""` | Superposition token, used to set merchant configuration during fixture creation |
| secrets.workerEnrollmentToken | string | `""` | Long random token that remote workers use to enrol. Required when `workers.enabled` |
| seedConfig | object | `{}` | Extra fields deep-merged into the first-boot configuration (files/loadtest.config.json), for example `fixtures.superposition.organization_id`. Secrets belong in `secrets`, not here. |
| service.grafanaPort | int | `4176` | Grafana embed port. Grafana panels are served from a separate origin |
| service.port | int | `4174` | Console port |
| service.type | string | `"ClusterIP"` | Service type |
| serviceAccount.annotations | object | `{}` | Annotations, for example `eks.amazonaws.com/role-arn` or `iam.gke.io/gcp-service-account` for RDS/ElastiCache/AlloyDB failover drills. Grant only the failover permissions those need. |
| serviceAccount.create | bool | `true` | Create a service account for the console |
| serviceAccount.name | string | `""` | Service account name. Defaults to the full name |
| workers.affinity | object | `{}` | Affinity |
| workers.enabled | bool | `false` | Run remote load workers. Each worker enrols with the console and runs one TPS shard |
| workers.nodeSelector | object | `{}` | Node selector. Keep workers off the nodes that run Hyperswitch |
| workers.replicas | int | `2` | Number of workers |
| workers.repository | string | `""` | Worker image, built from `loadtest/worker/Dockerfile`. Defaults to `image.repository` + `-worker` |
| workers.resources | object | `{"limits":{"memory":"4Gi"},"requests":{"cpu":"2","memory":"2Gi"}}` | Worker resources |
| workers.tag | string | `""` | Worker image tag. Defaults to `image.tag` |
| workers.tolerations | list | `[]` | Tolerations |
| workers.tps | int | `250` | TPS each worker advertises |
| workers.vus | int | `2500` | Virtual users each worker advertises |
