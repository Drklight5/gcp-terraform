# 0005 · NCC frente a peering entre hub y spokes

- **Estado:** vigente en el código (`connectivity_mode = "ncc"` por defecto, `peering` soportado).

## Contexto

La red es hub-and-spoke: un hub con la conectividad híbrida (VPN, BGP, DNS de reenvío hacia el datacenter) y una VPC spoke por entorno (dev, qa, prod). Los entornos deben estar aislados entre sí (la prueba de conectividad `dev-a-prod` espera `UNREACHABLE`) pero alcanzar el datacenter. El peering de VPC es **no transitivo**: un spoke no llega por el hub a otra VPC ni a las rutas aprendidas por VPN a menos que se resuelva aparte.

## Decisión

**Network Connectivity Center (NCC)** con topología `STAR` (`modules/network-hub`, `preset_topology = "STAR"`):

- El hub NCC lo crea `3-networks/hub`; cada spoke se une como radio VPC (`google_network_connectivity_spoke`) al grupo `edge` (`modules/network-spoke`).
- El radio híbrido de la VPN va en el grupo `center` (`modules/hybrid-connectivity`): sus rutas se propagan a `center` y `edge`, y los radios de los entornos (`edge`) solo llegan a `center`. Así cada entorno alcanza el datacenter pero **no a los otros entornos**.
- `connectivity_mode` es una variable (`ncc` | `peering`) y debe ser la misma en el hub y en los entornos. Con `peering`, el módulo crea el par de peerings spoke↔hub con importación y exportación de rutas personalizadas.
- El DNS sí usa peering de zonas: las zonas de cada entorno consultan al hub, que reenvía `corp.local` al DNS del datacenter.
- Cloud SQL y Memorystore usan acceso a servicios privados (peering con `servicenetworking`) sobre un rango reservado en cada spoke, independiente de NCC (ver [0006](0006-descarte-private-service-connect.md)).

## Alternativas

- **Peering de VPC entre hub y spokes** (`connectivity_mode = "peering"`, ya implementado). Más simple y sin costo adicional de NCC, pero no transitivo: la salida al datacenter por el hub requiere resolverlo con otras piezas, y el aislamiento entre spokes no sale de una topología. <!-- TODO: documentar el motivo concreto de preferir NCC en este proyecto (coste frente a funcionalidad, transitividad de rutas por VPN). -->
- **Shared VPC como única red.** Ya se usa para el proyecto host y los de servicio (un proyecto host por entorno en `full`; uno solo con `single`), pero no sustituye la conexión hub-spoke.
- **Topología `MESH` de NCC.** Permitiría comunicar spokes entre sí, contrario al aislamiento buscado.

## Consecuencias

- NCC tiene costo (`CLAUDE.md` lo lista entre los recursos caros), pero hoy el hub NCC existe siempre que `connectivity_mode = "ncc"`; no hay una variable `enable_` que lo apague. <!-- TODO: decidir si el hub NCC debe ir detrás de `enable_ncc`, como pide `CLAUDE.md`. --> En dev, la etapa 3 se destruye fuera de horario (`ephemeral-dev`) y el hub no se toca.
- Cambiar `connectivity_mode` en un entorno existente reemplaza los enlaces entre hub y spoke: planificarlo con ventana y revisar el plan.
- Hay un único punto de entrada híbrido (el hub): su caída o la de la VPN afecta a todos los entornos; hay alerta `vpn-down` en `1-org`.
- Los rangos CIDR de spokes y datacenter no deben solaparse (hay una `precondition` en `network-spoke` contra `onprem_cidrs`).
