# 0006 · Descarte de Private Service Connect (PSC)

- **Estado:** vigente en el código (no se usa PSC); el motivo del descarte queda por confirmar (ver TODO).

## Contexto

Los servicios gestionados (Cloud SQL, Memorystore) y las APIs de Google deben alcanzarse sin salir a Internet. GCP ofrece dos mecanismos privados para servicios gestionados: **acceso a servicios privados** (peering con una VPC del productor sobre un rango reservado) y **Private Service Connect** (endpoints con IP propia en la VPC del consumidor). Para las APIs de Google, además, el acceso privado puede resolverse con `restricted.googleapis.com`.

## Decisión

No se usa Private Service Connect. Se usan:

- **Acceso a servicios privados** para Cloud SQL y Memorystore: `modules/network-spoke` reserva un rango (`google_compute_global_address`, propósito `VPC_PEERING`) y crea la conexión `servicenetworking`. Cloud SQL se conecta con `ipv4_enabled = false` y `allocated_ip_range`.
- **`restricted.googleapis.com`** para las APIs de Google: ruta a `199.36.153.4/30` en cada spoke y zonas DNS privadas que resuelven `googleapis.com`, `gcr.io` y `pkg.dev` hacia ese rango (`modules/dns`), coherente con el perímetro de VPC Service Controls.

## Alternativas

- **Private Service Connect para Cloud SQL y las APIs de Google.** IP propia en la VPC del consumidor, sin reservar rangos. <!-- TODO: documentar por qué se descartó (por ejemplo, madurez del soporte en los módulos, coste de endpoints, compatibilidad con la réplica de DR o con VPC-SC). -->
- **IP públicas con redes autorizadas.** Descartada por la política de la organización de no tener IP públicas.

## Consecuencias

- Hay que planificar el CIDR de gestión (`managed_services`) en cada spoke sin solapar con el resto de la red.
- El peering de servicios privados no es transitivo: las máquinas del datacenter no alcanzan Cloud SQL por el hub sin configuración adicional. <!-- TODO: confirmar el acceso desde el datacenter a las bases en este diseño. -->
- Al destruir, la conexión de servicios privados queda ocupada unos minutos tras borrar Cloud SQL (el workflow `ephemeral-dev` espera 240 s antes de destruir la red).
- Adoptar PSC en el futuro se haría con un ADR nuevo que reemplace este.
