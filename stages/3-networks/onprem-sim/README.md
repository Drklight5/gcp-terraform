# onprem-sim

> **Solo para el demo. No es parte del entregable.** Simula un datacenter en GCP para probar la VPN, el BGP y el DNS del hub. Se despliega y se destruye aparte; nada del resto del repositorio depende de esta raíz.

| Pieza | Detalle |
| --- | --- |
| VPC `banorte-onprem-net-vpc` | Subred `192.168.0.0/24` dentro de `192.168.0.0/16`, que es lo que se anuncia al hub |
| HA VPN | Gateway, dos túneles y dos sesiones BGP hacia el gateway del hub, con la misma llave (`vpn-shared-secret`) |
| VM `banorte-onprem-sim-vm-ping` | `e2-micro`, Shielded VM, sin IP pública y sin cuenta de servicio. Responde ping desde los rangos de GCP |
| Cloud DNS | Zona privada `corp.local.` (`vm.corp.local` → la VM) y reenvío entrante, para que el hub consulte `corp.local` por la VPN |

Lee de `1-org` el proyecto (`project_ids["common_net_hub"]`) y de `2-security` el ID del secreto (`secret_ids["vpn-shared-secret"]`), en `remote_state.tf`.

## Etiquetas

`labels` (por defecto `app = "landing-zone"`, `owner = "equipo-plataforma"`, `cost_center = "0000"`) debe incluir `app`, `owner` y `cost_center`, como en 2-security. La raíz fija `env = "common"` y `managed_by = "terraform"` y las pone en todo recurso que acepte etiquetas, para pasar la política `[labels]` de OPA.

## Orden de aplicación

> Con los workflows (`apply.yml` aplica `hub` antes que `onprem-sim`) el orden se resuelve en dos merges: ver el [README de la etapa](../README.md#orden-de-aplicación-hub--onprem-sim). Lo de abajo describe los pasos a mano.

El hub y este lado se necesitan mutuamente: cada túnel exige que el gateway del otro lado ya exista. Por eso se aplica en tres pasos, con `create_tunnels` apagado al principio:

1. **onprem-sim** con `create_tunnels = false`: VPC, gateway HA VPN, VM y DNS.
2. **hub**, con `peer_gcp_gateway` = salida `vpn_gateway_self_link` de esta raíz y `onprem_dns_ip` = IP del reenvío entrante (abajo). Crea gateway, túneles, sesiones BGP y el radio híbrido de NCC.
3. **onprem-sim** con `create_tunnels = true`: túneles y sesiones BGP hacia el hub.

El ASN de este lado (`onprem_asn`, 64513) debe ser el `peer_asn` del hub, y `hub_asn` (64514) el `bgp_asn` del Cloud Router del hub; deben ser distintos. `bgp_link_cidrs` y `shared_secret_version` deben coincidir en los dos lados.

## IP del DNS on-premises

El reenvío entrante toma una IP de la subred. La raíz la lee con `data "google_compute_addresses"` (filtro `purpose = "DNS_RESOLVER"`, región de la VPC) y la publica en la salida `dns_inbound_forwarder_ip`, que es el `onprem_dns_ip` del módulo `dns`. Etapa 3 la lee por `remote_state`.

Si la salida es `null`, o el filtro no devuelve la dirección, léela a mano (solo lectura):

```bash
gcloud compute addresses list --project <proyecto> --filter="purpose=DNS_RESOLVER" --format="value(address,region)"
```

## Pruebas

Desde el hub, una VM debe responder `ping <vm_internal_ip>` y `dig vm.corp.local`. Las pruebas de Terraform están en `tests/` (`terraform test`); como `mock_provider` no admite recursos efímeros, usan `override_data`, `override_module` y un token falso.

## Backend

`backend "gcs" {}` con configuración parcial: `terraform init -backend-config="bucket=<bucket-semilla>" -backend-config="prefix=3-networks/onprem-sim"`.
