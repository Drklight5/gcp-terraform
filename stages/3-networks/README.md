# 3-networks

Redes del datacenter en GCP: un hub con la conexión al datacenter, una VPC por entorno y, solo para el demo, un datacenter simulado. Se ejecuta como `sa-tf-networks` (creada en `0-bootstrap`).

Cada raíz tiene su propio backend, `versions.tf`, `variables.tf`, `remote_state.tf` y `terraform.tfvars.example`: Terraform solo lee los `.tf` de la carpeta donde corre, así que la carpeta de la etapa ya no tiene archivos propios.

| Raíz | Prefijo del estado | Qué crea |
| --- | --- | --- |
| `hub` | `3-networks/hub` | VPC `banorte-hub-net-vpc` (`10.0.0.0/16`: `10.0.0.0/24` en us-central1 y `10.0.1.0/24` en us-east4), Cloud Routers, hub NCC (STAR) y la política de firewall jerárquica. Con `connect_onprem_sim`: HA VPN, radio híbrido de NCC y DNS (reenvío de `corp.local`) |
| `onprem-sim` | `3-networks/onprem-sim` | Datacenter simulado (`192.168.0.0/16`). **Solo demo**: ver su [README](onprem-sim/README.md) |
| `envs/dev`, `envs/qa`, `envs/prod` | `3-networks/<entorno>` | VPC del entorno (`network-spoke`, conectada al hub con NCC), política de firewall de red y, en prod, Cloud IDS, la VM de prueba y las pruebas de conectividad |

## Lectura de otras etapas

Cada raíz lee estados con `terraform_remote_state` **solo en `remote_state.tf`** y los traduce a `locals`; el resto del código usa `local.*`.

| Local | Sale de | Raíces |
| --- | --- | --- |
| `project_id` | `1-org`: `project_ids["common_net_hub"]` (hub) o `project_ids["<entorno>_net_spoke"]` (entornos) | todas |
| `tag_value_ids` | `1-org`: `tag_value_ids` (web, app, db, admin) | hub, entornos |
| `vpn_secret_id` | `2-security`: `secret_ids["vpn-shared-secret"]`, o `null` si aún no existe | hub |
| `hub_ncc_hub_id`, `hub_network_self_link` | `3-networks/hub`: `ncc_hub_id`, `network_self_link` | entornos |
| `onprem_gateway`, `onprem_dns_ip` | `3-networks/onprem-sim`: `vpn_gateway_self_link`, `dns_inbound_forwarder_ip` | hub, con `connect_onprem_sim` |
| `env_network_ids` | `3-networks/<entorno>`: `network_self_link` | hub, para los entornos de `dns_envs` |
| `tag_key_id`, `dev_project_id` | `1-org`: `tag_key_id`, `project_ids["dev_net_spoke"]` | prod |

Con `project_layout = single` de 1-org todas las claves de `project_ids` son el mismo proyecto (`banorte-common-lab`).

## Variables

Los workflows pasan `TF_VAR_org_id`, `TF_VAR_billing_account`, `TF_VAR_seed_project_id` y `TF_VAR_state_bucket`, y `TF_VAR_environment` en los entornos. Terraform ignora las que una raíz no declara; cada raíz declara solo las que usa:

| Variable | hub | envs | onprem-sim |
| --- | :-: | :-: | :-: |
| `org_id` (padre de las políticas de firewall) | ✔ | ✔ | |
| `seed_project_id` (proyecto de cuota, `user_project_override`) | ✔ | ✔ | |
| `state_bucket` | ✔ | ✔ | ✔ |
| `environment` (debe coincidir con la carpeta) | | ✔ | |

`billing_account` no se declara: ninguna raíz crea proyectos. El hub no recibe `environment`: es común a los tres entornos.

`connectivity_mode` (`ncc` por defecto) debe ser el mismo en el hub y en los entornos.

## Etiquetas

Cada raíz declara `labels` como 2-security (`app`, `owner` y `cost_center` obligatorias) y arma `merge(var.labels, { env = ..., managed_by = "terraform" })`: `env` es `hub`, `dev`, `qa` o `prod`. Los módulos reciben el mapa completo y lo ponen en todo recurso que lo acepte (la política OPA `[labels]` no exime `vpn_tunnel`, `ha_vpn_gateway`, `global_address` ni el hub y los radios de NCC).

## Plan IP

| Red | Rango | Subredes |
| --- | --- | --- |
| hub | `10.0.0.0/16` | `10.0.0.0/24` (us-central1), `10.0.1.0/24` (us-east4) |
| dev | `10.10.0.0/16` | app `10.10.0.0/20`, nodos GKE `10.10.16.0/20`, servicios GKE `10.10.32.0/20`, pods GKE `10.10.64.0/18`, servicios administrados `10.10.240.0/20` |
| qa | `10.20.0.0/16` | igual, con `10.20` |
| prod | `10.30.0.0/16` | igual, con `10.30`, más la subred DR `10.30.128.0/20` en us-east4 |
| onprem-sim | `192.168.0.0/16` | `192.168.0.0/24` |

El hub anuncia al datacenter el rango del hub, los tres entornos, `35.199.192.0/19` (DNS) y `199.36.153.4/30` (restricted.googleapis.com).

## Orden de aplicación: hub ↔ onprem-sim

Cada lado necesita algo del otro para crear sus túneles:

- El **hub** necesita el gateway HA VPN de onprem-sim (`peer_gcp_gateway`) y la IP de su reenvío de DNS (`onprem_dns_ip`), que salen de su estado.
- **onprem-sim** necesita que el gateway del hub ya exista. Su nombre es fijo (`banorte-hub-net-vpngw-us-central1`), así que no lee el estado del hub: solo espera a que exista.

`apply.yml` aplica `hub` antes que `onprem-sim`. Para que ninguno falle al primer apply, todo lo que depende del otro lado está detrás de dos variables con valor por defecto `false`, y **conectarlos es un cambio de esos valores por defecto**: los workflows solo guardan `TF_VAR_*` fijos, no hay `terraform.tfvars` en CI, y un merge aplica las raíces cuyos archivos cambiaron.

El hub lee el estado de onprem-sim con `terraform_remote_state` solo con `connect_onprem_sim = true` (`count`). En GCS un estado que no existe devuelve salidas vacías, no un error: los `defaults` (`null`) evitan el error de atributo y `terraform_data.onprem_sim_ready` detiene el plan con un mensaje claro. Los entornos usan `defaults` con un hub de relleno para que `pr-plan` evalúe antes de que el hub se aplique; aplicar con ese relleno falla en la API.

### Secuencia exacta con los workflows actuales

`apply.yml` solo aplica las raíces cuyos archivos cambiaron en el merge (y en un merge nunca qa ni prod); `onprem-sim` además exige la variable del repositorio `ENABLE_ONPREM_SIM = true`. La promoción manual nunca aplica `onprem-sim`. Por eso el gateway de onprem-sim solo se crea cuando **un merge toca `onprem-sim` con esa variable activa**.

**Antes de empezar:** `ENABLE_ONPREM_SIM = true` en Settings → Variables; `vpn-shared-secret` con una versión cargada; `roles/resourcemanager.tagUser` aplicado a `sa-tf-networks`.

| Paso | Qué se hace | Qué aplica `apply.yml` | Variables | Resultado |
| --- | --- | --- | --- | --- |
| 1 | Merge de este PR | `hub`, `onprem-sim` y `envs/dev`, en ese orden | `connect_onprem_sim = false`, `create_tunnels = false` | Hub, NCC y política jerárquica. **Primera vez que se crea el gateway de onprem-sim**, con su VPC, VM y DNS. Dev |
| 2 | Revisar el estado de onprem-sim | nada | | Deben existir `vpn_gateway_self_link` y `dns_inbound_forwarder_ip` (ver abajo) |
| 3 | Merge de un PR que cambia `connect_onprem_sim` a `true` en `hub/variables.tf` y `create_tunnels` a `true` en `onprem-sim/variables.tf` | `hub` y después `onprem-sim` | las dos en `true` | El hub lee el gateway y la IP de DNS, y crea VPN, BGP, radio híbrido y reenvío de `corp.local`; onprem-sim crea sus túneles |
| 4 | Merge de un PR que pone `dns_envs = ["dev"]` en `hub/variables.tf` | `hub` | | Zonas de dev |
| 5 | Promover qa (`gh workflow run apply.yml -f etapa=3-networks -f entorno=qa`) | `hub` y `envs/qa` | | VPC de qa |
| 6 | Merge de un PR que agrega `"qa"` a `dns_envs` | `hub` | | Zonas de qa |
| 7 | Promover prod (`-f entorno=prod`) | `hub`, `envs/prod` y el job `connectivity` | | VPC de prod; la prueba `dev-a-prod` debe dar `UNREACHABLE` |
| 8 | Merge de un PR que agrega `"prod"` a `dns_envs`, y otro que pone `enable_onprem_test` (y, si se quiere, `enable_test_vm`) en `true` en `envs/prod/variables.tf`. Este último se aplica **promoviendo prod de nuevo** | `hub`; después `hub` y `envs/prod` | | Zonas de prod; la prueba `prod-a-onprem` debe dar `REACHABLE` |

Notas:

- **Paso 1:** `onprem-sim` se selecciona porque este PR borra `backend.tf`, `versions.tf` y `terraform.tfvars.example` de la carpeta de la etapa, y `detect_targets.py` trata un cambio en archivos comunes de la etapa como cambio de todas sus raíces. Confirma en el job `detect` (lista `selected`) que aparece `3-networks/onprem-sim`; si `ENABLE_ONPREM_SIM` no estaba activa o ya se aplicó antes, haz un merge que toque un `.tf` de `onprem-sim` (p. ej. el del paso 3 con `create_tunnels = false`) para crear el gateway.
- **Paso 2:** el hub se detiene con un error claro (`terraform_data.onprem_sim_ready`) si activas `connect_onprem_sim` sin gateway o sin IP de DNS en el estado. Lee las salidas con `terraform -chdir=stages/3-networks/onprem-sim output` (con el backend inicializado). Si `dns_inbound_forwarder_ip` es `null`, léela con el comando de [onprem-sim](onprem-sim/README.md#ip-del-dns-on-premises) y ponla como `onprem_dns_ip` en el mismo PR del paso 3.
- **Pasos 4 a 8:** agrega un entorno a `dns_envs` solo **después** de aplicarlo: leer el estado de un entorno que no existe falla, y cada promoción vuelve a aplicar el hub.
- Un merge solo aplica el hub con el entorno `dev` de GitHub; la promoción lo aplica con `qa` o `prod`.
- Antes del paso 3, `shared_secret_version`, `bgp_link_cidrs`, `onprem_asn` y `hub_asn` deben coincidir en los dos lados (los valores por defecto ya coinciden).

Con un datacenter real, el hub se conecta con `peer_external_ips` del módulo `hybrid-connectivity` y no hace falta onprem-sim ni estas pasadas.

## Promoción a qa y prod

`apply.yml` promueve una etapa por ejecución (`etapa = 3-networks`, `entorno = qa|prod`): aplica el hub y después `envs/<entorno>`. Promueve primero qa y después prod, y dev antes que prod (la prueba `dev-a-prod` necesita la VPC de dev).

## Pruebas de conectividad (prod)

`envs/prod` crea las pruebas con el módulo `connectivity-tests`; Terraform no ve su resultado, así que el job `connectivity` de `apply.yml` lo lee después del apply de `envs/prod` (`rerun` y `describe` con `gcloud`), lo publica en el resumen del job y falla si no coincide con `expected_result`. `4-projects` espera a ese job.

| Prueba | Origen → destino | Esperado | Cuándo existe |
| --- | --- | --- | --- |
| `dev-a-prod` | IP de la subred app de dev → IP de la subred app de prod, TCP 443 | `UNREACHABLE` | Siempre |
| `prod-a-onprem` | IP de la subred app de prod → `banorte-onprem-sim-vm-ping`, ICMP | `REACHABLE` | Con `enable_onprem_test = true`, cuando la VPN del paso 3 esté arriba |

Los orígenes son IP de la subred, sin VM: la prueba no depende de `enable_test_vm`.

## VM de prueba (prod)

`enable_test_vm = false` por defecto. Con `true`, crea `banorte-prod-net-vm-test` en la subred app: `e2-micro`, Shielded VM, sin IP pública y sin cuenta de servicio, con la etiqueta segura `admin` (la política jerárquica del hub permite 22 y 3389 desde IAP solo a las VM con esa etiqueta). Para probar el DNS y el ping:

```bash
gcloud compute ssh banorte-prod-net-vm-test --tunnel-through-iap --zone <test_vm_zone> --project <host_project_id>
getent hosts vm.corp.local        # DNS: prod → hub (peering) → reenvío → DNS de onprem-sim
ping -c 3 <vm_internal_ip>        # salida de onprem-sim
```

Requiere `dns_envs` con `prod` (pasos 4 a 8) y quien entra necesita `roles/iap.tunnelResourceAccessor` y acceso por OS Login.

## Costos

`enable_cloud_ids` (Cloud IDS y espejo de paquetes), `enable_test_vm` y `enable_onprem_test` son `false` por defecto y solo existen en prod. El hub NCC y los Cloud Routers existen siempre; la HA VPN y el DNS de reenvío, solo con `connect_onprem_sim`.

## Permisos de `sa-tf-networks`

`0-bootstrap` ya da los roles de red, DNS, NCC, IDS, pruebas de conectividad y política jerárquica. Para lo que crean estas raíces falta uno, en la organización como los demás:

| Rol | Para qué |
| --- | --- |
| `roles/resourcemanager.tagUser` | Usar las etiquetas seguras de 1-org en las reglas de las dos políticas y en la VM de prueba de prod (`params.resource_manager_tags`) |

## Pruebas

Cada raíz tiene `tests/*.tftest.hcl` con `override_data` para las lecturas de estado:

```bash
for d in hub envs/dev envs/qa envs/prod onprem-sim; do
  terraform -chdir=stages/3-networks/$d init -backend=false && terraform -chdir=stages/3-networks/$d test
done
```

`mock_provider` no admite recursos efímeros (Terraform 1.16): el hub y onprem-sim, que leen la llave de la VPN, usan el proveedor `google` real con un token falso y `override_module`, así que no ven los valores que calcula GCP. Los entornos usan proveedores simulados.

## Backend

`backend "gcs" {}` con configuración parcial en cada raíz: `terraform init -backend-config="bucket=<bucket-semilla>" -backend-config="prefix=3-networks/<raíz>"`, con `<raíz>` = `hub`, `onprem-sim`, `dev`, `qa` o `prod` (el prefijo de los entornos no lleva `envs/`).
