# Rotación de llaves

Qué llaves hay, cuándo rotan solas y cómo rotarlas a mano o dar acceso a un servicio nuevo. Las llaves viven en `stages/2-security` (`kms.tf`).

## Qué hay

Dos key rings en el proyecto de seguridad, uno por región: `banorte-common-sec-kr-uc1` (`us-central1`) y `banorte-common-sec-kr-ue4` (`us-east4`). Cada uno con seis llaves de cifrado simétrico (`ENCRYPT_DECRYPT`), `banorte-common-sec-<servicio>`:

| Servicio (`key_members`) | Llave |
|---|---|
| `sql` | `banorte-common-sec-sql` |
| `storage` | `banorte-common-sec-storage` |
| `filestore` | `banorte-common-sec-filestore` |
| `pd` | `banorte-common-sec-pd` |
| `gke` | `banorte-common-sec-gke` |
| `secrets` | `banorte-common-sec-secrets` |

Además, `0-bootstrap` crea la llave `banorte-bootstrap-seed-tfstate` que cifra el bucket de estado.

## Rotación automática

- Todas rotan cada `rotation_period` (variable de `2-security`; por defecto 90 días = `7776000s`, el máximo que admite el módulo `kms`: entre 1 y 90 días).
- La rotación **crea una versión nueva** y la marca como primaria. Los datos ya cifrados siguen legibles: las versiones anteriores quedan habilitadas.
- Cambiar el periodo: modificar `rotation_period`, PR y merge (`2-security` se aplica con el entorno `org`). Aplica a las versiones futuras.

## Rotación manual (sospecha de compromiso o simulacro)

Crear una versión nueva y hacerla primaria:

```bash
gcloud kms keys versions create --key=banorte-common-sec-<servicio> \
  --keyring=banorte-common-sec-kr-uc1 --location=us-central1 --project=<proyecto-de-seguridad> --primary
```

Repetir en `kr-ue4` / `us-east4` (la réplica de DR y los recursos de DR usan la llave de esa región).

Qué pasa con los datos existentes:

| Recurso | Efecto de rotar |
|---|---|
| Cloud Storage, Persistent Disk, Cloud SQL, Filestore | Los objetos o discos ya cifrados siguen con la versión anterior hasta que se reescriben o se vuelve a cifrar (`gcloud storage objects rewrite`, etc.). <!-- TODO: documentar el procedimiento de re-cifrado por servicio; no está en el repositorio. --> |
| Secret Manager | Las versiones nuevas del secreto usan la llave primaria vigente. |

> **No destruyas versiones antiguas** hasta confirmar que ningún dato las usa: destruir una versión hace irrecuperables los datos cifrados con ella. Deshabilita primero (`gcloud kms keys versions disable`), observa y solo después programa la destrucción.

El estado de Terraform no cambia con las versiones: el recurso `google_kms_crypto_key` no las modela. Un `plan` posterior no debe proponer cambios por la rotación (si lo hace, es drift: ver [respuesta-drift.md](respuesta-drift.md)).

## Dar acceso a un servicio nuevo

Los agentes de servicio usan la llave con `roles/cloudkms.cryptoKeyEncrypterDecrypter`, otorgado desde `key_members` de `2-security` (por servicio, en las dos regiones):

1. Obtener el agente (por ejemplo `serviceAccount:service-<número>@gcp-sa-cloud-sql.iam.gserviceaccount.com`). Con `project_layout = full`, la salida `kms_service_agents` de `4-projects` los lista.
2. Agregarlo a `key_members` bajo su clave (`sql`, `storage`, `filestore`, `pd`, `gke` o `secrets`) en `terraform.tfvars` de `2-security` o por la variable.
3. PR, revisión de `pr-plan` (solo bindings IAM nuevos) y merge.

Con `project_layout = single`, `4-projects` ya da el rol sobre `banorte-common-lab` a los agentes.

## Lo que no se puede hacer

- **Borrar key rings o llaves:** Cloud KMS no lo permite; el código lo refleja con `prevent_destroy`. Cambiar de llave en un recurso existente suele implicar recrearlo: revisa el plan.
- **Cambiar la región de una llave:** la llave debe estar en la misma región que el recurso. No existe migración: se crea el recurso nuevo con la llave de la otra región.

## Verificación

```bash
gcloud kms keys list --keyring=banorte-common-sec-kr-uc1 --location=us-central1 --project=<proyecto-de-seguridad> \
  --format="table(name.basename(),primary.name.basename(),nextRotationTime)"
```

- Cada llave tiene versión primaria y `nextRotationTime` a ≤ 90 días.
- `terraform plan` de `2-security` sin cambios.
