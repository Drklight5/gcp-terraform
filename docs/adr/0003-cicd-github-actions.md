# 0003 · CI/CD: GitHub Actions frente a Cloud Build e Infrastructure Manager

- **Estado:** vigente en el código; el motivo frente a las alternativas queda por confirmar (ver TODO).

## Contexto

Las etapas 1 a 5 se planifican y aplican desde un pipeline, con credenciales de corta vida, revisión humana en qa y prod, y sin secretos en el repositorio. El repositorio es **público**: los logs no pueden mostrar la cuenta de facturación, el ID de la organización ni correos.

## Decisión

**GitHub Actions** con **Workload Identity Federation** (WIF), sin llaves de cuenta de servicio:

- `pr-validate`, `pr-plan` (plan, políticas OPA con Conftest, costo con Infracost y comentario en el PR), `apply` (dev y `org` al merge; qa y prod por promoción manual), `drift`, `ephemeral-dev` e `integration`.
- Una cuenta `sa-tf-*` por etapa, suplantada vía WIF; el proveedor solo acepta tokens de este repositorio (`assertion.repository`).
- Entornos de GitHub (`org`, `dev`, `qa`, `prod`) con revisores obligatorios en `org` y `prod`; el workflow comprueba que existan y estén protegidos antes de aplicar.
- Scripts propios (`.github/scripts`) para detectar raíces, enmascarar salidas (`mask.py`) y resumir planes sin publicar valores.
- Acciones fijadas por SHA de commit.

## Alternativas

- **Cloud Build.** Nativo de GCP (cuentas de servicio y registros dentro del proyecto). <!-- TODO: documentar por qué se descartó (por ejemplo, integración con PR y entornos de GitHub, costo, equipo). -->
- **Infrastructure Manager** (servicio administrado de Terraform de Google). <!-- TODO: documentar por qué se descartó (versiones de Terraform y proveedores soportadas, políticas OPA, planes por PR, promoción por entornos). Verificar que lo que se anote esté vigente en su documentación. -->
- **Aplicar a mano desde una estación.** Solo `0-bootstrap` se hace así, porque crea la identidad y el estado de los que depende el resto.

## Consecuencias

- Cualquier workflow del repositorio puede suplantar las cuentas `sa-tf-*` si el token OIDC lo permite. El riesgo mayor es `sa-tf-org` (con `organizationAdmin`): quien pueda subir una rama podría llegar a controlar la organización. Pendiente registrado en `stages/0-bootstrap/README.md`: restringir la suplantación a la rama principal o a un entorno de GitHub.
- Los logs son públicos: hay que enmascarar y no publicar planes como artefactos.
- Las variables y secretos de GitHub (`WIF_PROVIDER`, `STATE_BUCKET`, `SA_TF_*`, `GCP_*`) son parte de la configuración operativa; se cargan tras `0-bootstrap`.
- Los crons de GitHub usan UTC; los workflows programados están comentados mientras se use la prueba gratuita.
- Cambiar de herramienta implica reescribir la promoción por entornos, la detección de raíces y la autenticación.
