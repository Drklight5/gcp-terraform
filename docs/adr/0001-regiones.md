# 0001 · Regiones: `us-central1` primaria y `us-east4` DR

- **Estado:** vigente en el código; fundamento por confirmar (ver TODO).

## Contexto

La landing zone necesita una región primaria y una de recuperación ante desastres (DR). Las organizaciones de GCP pueden restringir dónde se crean los recursos, y el DR depende de que datos, llaves y red existan también en la segunda región. La meta de DR de prod es un **RTO de 4 horas** (`docs/runbooks/conmutacion-dr.md`).

## Decisión

- Solo dos regiones: **`us-central1` (primaria)** y **`us-east4` (DR)**.
- Se hace cumplir en tres capas:
  1. Política de organización `gcp.resourceLocations` (`stages/1-org/policies.tf`), solo esas dos.
  2. Validación en las variables de los módulos (`primary_region`, `dr_region`, `region`, `location`: `contains(["us-central1","us-east4"], …)`).
  3. Política OPA `policies/regions.rego` sobre el plan (`allowed_regions`).
- DR de prod: réplica de Cloud SQL en `us-east4`, clúster GKE de respaldo detrás de `enable_dr_cluster`, subred y rangos secundarios de DR en la VPC, un key ring de KMS por región (`banorte-common-sec-kr-uc1`, `banorte-common-sec-kr-ue4`) y subredes hub en ambas regiones.

## Alternativas

- **Otras regiones de EE. UU. u otros continentes.** <!-- TODO: indicar qué regiones se evaluaron (por ejemplo, regiones más cercanas al datacenter físico o a los usuarios) y por qué se descartaron; no está en el repositorio. -->
- **Una sola región con alta disponibilidad por zonas.** No cumple el requisito de DR regional que modela el código (réplica, clúster y llaves en la segunda región).
- **DR multirregional de Cloud Storage/Spanner.** No se usa. <!-- TODO: confirmar si se consideró. -->

## Consecuencias

- Cualquier recurso nuevo debe caber en esas dos regiones; las tres capas lo rechazan en el plan o en la creación.
- Cada servicio con CMEK necesita su llave en la región del recurso: una llave solo sirve en su región.
- El DR cuesta: la réplica y el clúster de respaldo se mantienen o se activan bajo `enable_*` (ver `CLAUDE.md`, «Costos»).
- Ampliar las regiones obliga a cambiar la política de organización, las validaciones y `policies/regions.rego` a la vez.
- **TODO:** documentar el motivo de elegir `us-central1` y `us-east4` (latencia hacia el datacenter físico, precio, servicios disponibles, requisitos regulatorios).
