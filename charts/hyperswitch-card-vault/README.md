# hyperswitch-card-vault

![Version: 0.1.12](https://img.shields.io/badge/Version-0.1.12-informational?style=flat-square) ![Type: application](https://img.shields.io/badge/Type-application-informational?style=flat-square) ![AppVersion: 0.9.0](https://img.shields.io/badge/AppVersion-0.9.0-informational?style=flat-square)

"application"
A Helm chart for creating Hyperswitch Card Vault

## Requirements

| Repository | Name | Version |
|------------|------|---------|
| https://charts.bitnami.com/bitnami | postgresql | 15.5.38 |

## Configuration

### Backend Selection

The chart supports three backend options for secrets management:
- `local` (default): No encryption for secrets
- `aws`: AWS KMS for secrets encryption
- `vault`: HashiCorp Vault for secrets management

Set the backend using:
```yaml
backend: local  # or 'aws' or 'vault'
```

### Backend-Specific Configuration

#### Existing locker Secret

To use a Secret provisioned outside Helm, including by External Secrets Operator, set:

```yaml
secrets:
  existingSecret: card-vault-credentials
```

The Secret must exist in the release namespace and provide the database password, locker private key, and public tenant keys. Include any additional keys required by the selected backend or custodian unlock. In `enabled_with_mtls` mode, the Secret must also provide `LOCKER__EXTERNAL_KEY_MANAGER__CA_CERT` and `LOCKER__API_CLIENT__IDENTITY`.

If the chart configures External Secrets Operator, set the ExternalSecret's `targetName` to the same name. If migrating an existing Helm release, provision a different Secret first: removing the chart-generated Secret from the release can cause Helm to delete the old object on upgrade.

#### Health probes

Readiness uses `/health/runtime-config` with `x-tenant-id: public` to wait for the tenant to initialize without running database writes. If the deployment uses a different tenant, override `readinessProbe.httpGet.httpHeaders`. For an older Card Vault image that lacks this endpoint, set `readinessProbe.httpGet.path` to `/health`. Liveness continues to use `/health`.

#### AWS KMS Backend
When using AWS KMS (`backend: aws`), configure:
```yaml
backend: aws

secrets:
  aws:
    key_id: "your-kms-key-id"
    region: "us-east-1"

server:
  annotations:
    eks.amazonaws.com/role-arn: "arn:aws:iam::ACCOUNT_ID:role/ROLE_NAME"
```

#### HashiCorp Vault Backend
When using HashiCorp Vault (`backend: vault`), configure:
```yaml
backend: vault

secrets:
  vault:
    token: "your-vault-token"

server:
  vault:
    url: "http://vault.example.com:8200"
```

### TLS Configuration

To enable TLS for the card vault server:
```yaml
secrets:
  tls:
    certificate: |
      -----BEGIN CERTIFICATE-----
      ...
      -----END CERTIFICATE-----
    private_key: |
      -----BEGIN PRIVATE KEY-----
      ...
      -----END PRIVATE KEY-----
```

### External Key Manager with mTLS

To enable mTLS for external key manager:
```yaml
server:
  externalKeyManager:
    url: "https://keymanager.example.com:5000"

secrets:
  external_key_manager:
    cert: |
      -----BEGIN CERTIFICATE-----
      ...
      -----END CERTIFICATE-----
  api_client:
    identity: |
      -----BEGIN CERTIFICATE-----
      ...
      -----END CERTIFICATE-----
```

### Database Configuration

The chart supports both internal (Bitnami PostgreSQL) and external PostgreSQL:

#### Internal PostgreSQL (default)
```yaml
postgresql:
  enabled: true
  auth:
    username: db_user
    password: your-secure-password
    database: locker-db
```

#### External PostgreSQL
```yaml
postgresql:
  enabled: false

external:
  postgresql:
    enabled: true
    config:
      host: postgres.example.com
      port: 5432
      username: db_user
      password: your-secure-password
      database: locker-db
```

## Values

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| autoscaling.enabled | bool | `false` | Enable a HorizontalPodAutoscaler for hyperswitch-card-vault |
| autoscaling.maxReplicas | int | `4` |  |
| autoscaling.minReplicas | int | `1` |  |
| autoscaling.targetCPUUtilizationPercentage | int | `80` |  |
| autoscaling.targetMemoryUtilizationPercentage | string | `""` |  |
| backend | string | `"local"` |  |
| external.postgresql.config.database | string | `nil` |  |
| external.postgresql.config.host | string | `nil` |  |
| external.postgresql.config.password | string | `nil` |  |
| external.postgresql.config.port | string | `nil` |  |
| external.postgresql.config.username | string | `nil` |  |
| external.postgresql.enabled | bool | `false` |  |
| externalSecretsOperator.enabled | bool | `false` | Enable External Secrets Operator resources |
| externalSecretsOperator.externalSecrets.secrets | list | `[{"creationPolicy":"Owner","dataFrom":[{"extract":{"key":"HyperswitchLockerSecret"}}],"name":"locker-secrets","refreshInterval":"1h","targetName":"locker-secrets"}]` | List of external secrets to create. To let ESO own the locker Secret, set secrets.existingSecret to the same name as the ExternalSecret targetName. |
| externalSecretsOperator.secretStore.name | string | `"hyperswitch-vault-secret-store"` | Name of the SecretStore |
| externalSecretsOperator.secretStore.provider | object | `{"aws":{"auth":{"jwt":{"serviceAccountRef":{"name":"hyperswitch-vault-eso-sa"}}},"region":"us-west-2","service":"SecretsManager"}}` | Provider configuration (matches External Secrets Operator format) You can use any supported provider here see: https://external-secrets.io/latest/ |
| externalSecretsOperator.serviceAccount.annotations | object | `{}` | Annotations for the service account (e.g., IRSA role) |
| externalSecretsOperator.serviceAccount.create | bool | `true` | Create service account |
| externalSecretsOperator.serviceAccount.extraLabels | object | `{}` | Extra labels for the service account |
| externalSecretsOperator.serviceAccount.name | string | `""` | Name of the service account (default: hyperswitch-vault-eso-sa) |
| global.affinity | object | `{}` |  |
| global.annotations | object | `{}` |  |
| global.imageRegistry | string | `nil` |  |
| global.tolerations | list | `[]` |  |
| initDB.checkPGisUp.image | string | `"postgres:16-alpine3.19"` |  |
| initDB.checkPGisUp.imageRegistry | string | `"docker.io"` |  |
| initDB.checkPGisUp.maxAttempt | int | `30` |  |
| initDB.enable | bool | `true` |  |
| initDB.migration.dieselInstaller | string | `"https://github.com/diesel-rs/diesel/releases/latest/download/diesel_cli-installer.sh"` | Installer for diesel_cli; pin a release URL for reproducible migration tooling |
| initDB.migration.image | string | `"debian:trixie-slim"` | Base image with bash and apt-get; the migration Job installs diesel_cli 2.x to support non-transactional index migrations |
| initDB.migration.imageRegistry | string | `"docker.io"` |  |
| livenessProbe | object | `{"failureThreshold":10,"httpGet":{"path":"/health","port":8080,"scheme":"HTTP"},"initialDelaySeconds":5,"periodSeconds":30,"successThreshold":1,"timeoutSeconds":30}` | The liveness probe configuration for the tartarus container |
| multiAz.enabled | bool | `false` | Prefer to spread this workload's replicas across zones. Enable independently of the PDB. |
| multiAz.maxSkew | int | `1` | Maximum difference in matching pod counts between eligible topology domains. |
| multiAz.topologyKey | string | `"topology.kubernetes.io/zone"` | Node label identifying a topology domain. |
| multiAz.whenUnsatisfiable | string | `"ScheduleAnyway"` | Use ScheduleAnyway to prefer even placement, or DoNotSchedule to require it. |
| podDisruptionBudget.enabled | bool | `false` | Create a PodDisruptionBudget for Card Vault. Enabling either the PDB or multiAz adds release labels and rolls the existing pods. |
| podDisruptionBudget.maxUnavailable | string | `nil` | Maximum unavailable pods (count or percentage). Set only one of the two limits. |
| podDisruptionBudget.minAvailable | string | `nil` | Minimum available pods (count or percentage). Defaults to 50% when both limits are unset. |
| postgresql.architecture | string | `"standalone"` |  |
| postgresql.auth.database | string | `"locker-db"` |  |
| postgresql.auth.password | string | `"dummyPassword"` |  |
| postgresql.auth.username | string | `"db_user"` |  |
| postgresql.enabled | bool | `true` |  |
| postgresql.image.repository | string | `"bitnamilegacy/postgresql"` |  |
| postgresql.image.tag | string | `"16.1.0-debian-11-r18"` |  |
| postgresql.nameOverride | string | `"locker-db"` |  |
| postgresql.primary.name | string | `""` |  |
| postgresql.primary.resources.requests.cpu | string | `"100m"` |  |
| postgresql.primary.tolerations | list | `[]` |  |
| readinessProbe | object | `{"failureThreshold":10,"httpGet":{"httpHeaders":[{"name":"x-tenant-id","value":"public"}],"path":"/health/runtime-config","port":8080,"scheme":"HTTP"},"initialDelaySeconds":5,"periodSeconds":50,"successThreshold":1,"timeoutSeconds":30}` | Checks that the public tenant is initialized without running database diagnostics. |
| replicaCount | int | `1` | Number of replicas, ignored when autoscaling.enabled is true |
| resources | object | `{"limits":{"cpu":"500m","memory":"512Mi"},"requests":{"cpu":"100m","memory":"200Mi"}}` | Resource requests/limits for the tartarus container |
| secrets.api_client.identity | string | `""` |  |
| secrets.aws.key_id | string | `""` |  |
| secrets.aws.region | string | `"us-east-1"` |  |
| secrets.database.password | string | `"dummyPassword"` |  |
| secrets.existingSecret | string | `""` | Name of an existing Secret in the release namespace. When set, the chart does not create the locker Secret. |
| secrets.external_key_manager.caCert | string | `""` |  |
| secrets.gcp.key_id | string | `""` |  |
| secrets.gcp.key_ring_id | string | `""` |  |
| secrets.gcp.location_id | string | `""` |  |
| secrets.gcp.project_id | string | `""` |  |
| secrets.locker_private_key | string | "-----BEGIN RSA PRIVATE KEY-----...-----END RSA PRIVATE KEY-----" | To create this key pairs, follow the instructions provided here: </br> # Generating the private keys <pre>openssl genrsa -out locker-private-key.pem 2048</pre> <pre>openssl genrsa -out tenant-private-key.pem 2048</pre> # Generating the public keys </br> <pre>openssl rsa -in locker-private-key.pem -pubout -out locker-public-key.pem</pre> <pre>openssl rsa -in tenant-private-key.pem -pubout -out tenant-public-key.pem</pre> The private key for the locker from locker-private-key.pem |
| secrets.tls.certificate | string | `""` |  |
| secrets.tls.private_key | string | `""` |  |
| secrets.vault.token | string | `""` |  |
| server.affinity | object | `{}` |  |
| server.annotations | object | `{}` |  |
| server.awsKms.keyId | string | `""` |  |
| server.awsKms.region | string | `""` |  |
| server.database.pool_size | int | `5` | Locker database connection pool size |
| server.external_key_manager.mode | string | `"disabled"` |  |
| server.external_key_manager.url | string | `"http://localhost:5000"` |  |
| server.extra.env | object | `{}` |  |
| server.host | string | `"0.0.0.0"` |  |
| server.image | string | `"juspaydotin/hyperswitch-card-vault:v0.9.0"` |  |
| server.imageRegistry | string | `"docker.juspay.io"` |  |
| server.metrics.background_metrics_collection_interval_secs | int | `15` |  |
| server.metrics.host | string | `"0.0.0.0"` |  |
| server.metrics.mode | string | `""` |  |
| server.metrics.port | int | `9101` |  |
| server.pod.annotations | object | `{}` |  |
| server.port | string | `"8080"` |  |
| server.vault.url | string | `"http://127.0.0.1:8200"` |  |
| server.version | string | `"v0.9.0"` |  |
| serviceMonitor.enabled | bool | `false` | Create a ServiceMonitor (only takes effect when server.metrics.mode is "prometheus") |
| serviceMonitor.interval | string | `""` |  |
| serviceMonitor.labels | object | `{}` |  |
| serviceMonitor.metricRelabelings | list | `[]` |  |
| serviceMonitor.namespace | string | `""` |  |
| serviceMonitor.path | string | `"/metrics"` |  |
| serviceMonitor.portName | string | `"metrics"` |  |
| serviceMonitor.scheme | string | `"http"` |  |
| serviceMonitor.scrapeTimeout | string | `""` |  |
| tenant_secrets.public.master_key | string | `"8283d68fdbd89a78aef9bed8285ed1cd9310012f660eefbad865f20a3f3dd9498f06147da6a7d9b84677cafca95024990b3d2296fbafc55e10dd76df"` |  |
| tenant_secrets.public.public_key | string | "-----BEGIN PUBLIC KEY-----...-----END PUBLIC KEY-----" | The public key for the tenant from tenant_secrets-public-public_key.pem |
| tenant_secrets.public.redis_key_prefix | string | `"public"` | Unique Redis namespace for this tenant, required by the v0.9.0 release binary even when KV storage is disabled |
| tenant_secrets.public.schema | string | `"public"` |  |
| vaultKeysJob.checkVaultService.api.decryptPath | string | `"/custodian/decrypt"` |  |
| vaultKeysJob.checkVaultService.api.healthPath | string | `"/health/diagnostics"` |  |
| vaultKeysJob.checkVaultService.api.key1Path | string | `"/custodian/key1"` |  |
| vaultKeysJob.checkVaultService.api.key2Path | string | `"/custodian/key2"` |  |
| vaultKeysJob.checkVaultService.api.tenantHeader | string | `"x-tenant-id"` |  |
| vaultKeysJob.checkVaultService.api.tenantId | string | `"public"` |  |
| vaultKeysJob.checkVaultService.image | string | `"curlimages/curl:8.7.1"` |  |
| vaultKeysJob.checkVaultService.imageRegistry | string | `"docker.io"` |  |
| vaultKeysJob.checkVaultService.maxAttempt | int | `30` |  |
| vaultKeysJob.checkVaultService.port | int | `80` |  |
| vaultKeysJob.enabled | bool | `true` |  |
| vaultKeysJob.keys.key1 | string | `"3c82773a6621feee3d5e0ce96654bf1f"` |  |
| vaultKeysJob.keys.key2 | string | `"7de95dbbd5d020e6b2a44847b8942bf5"` |  |

## Examples

### Example 1: Local Development
```yaml
backend: local

postgresql:
  enabled: true
  auth:
    password: "dev-password"

tenant_secrets:
  public:
    master_key: "your-master-key"
    public_key: |
      -----BEGIN PUBLIC KEY-----
      ...
      -----END PUBLIC KEY-----
```

### Example 2: Production with AWS KMS
```yaml
backend: aws

secrets:
  aws:
    key_id: "arn:aws:kms:us-east-1:123456789012:key/12345678-1234-1234-1234-123456789012"
    region: "us-east-1"
  database:
    password: "encrypted-password"

server:
  annotations:
    eks.amazonaws.com/role-arn: "arn:aws:iam::123456789012:role/hyperswitch-card-vault"

external:
  postgresql:
    enabled: true
    config:
      host: "prod-postgres.example.com"
      port: 5432
      username: "vault_user"
      password: "encrypted-password"
      database: "card_vault"
```

### Example 3: Production with HashiCorp Vault
```yaml
backend: vault

secrets:
  vault:
    token: "hvs.your-vault-token"

server:
  vault:
    url: "https://vault.example.com:8200"

# Enable TLS
secrets:
  tls:
    certificate: |
      -----BEGIN CERTIFICATE-----
      ...
      -----END CERTIFICATE-----
    private_key: |
      -----BEGIN PRIVATE KEY-----
      ...
      -----END PRIVATE KEY-----
```

## Key Generation

### Generate Master Key
```bash
cargo install --git https://github.com/juspay/hyperswitch-card-vault --root . && \
./bin/utils master-key && \
rm ./bin/utils && rmdir ./bin
```

### Generate Key Pairs
```bash
# Generate private keys
openssl genrsa -out locker-private-key.pem 2048
openssl genrsa -out tenant-private-key.pem 2048

# Generate public keys
openssl rsa -in locker-private-key.pem -pubout -out locker-public-key.pem
openssl rsa -in tenant-private-key.pem -pubout -out tenant-public-key.pem
```

----------------------------------------------
Autogenerated from chart metadata using [helm-docs v1.14.2](https://github.com/norwoodj/helm-docs/releases/v1.14.2)
