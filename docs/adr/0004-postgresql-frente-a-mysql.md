# 0004 · PostgreSQL frente a MySQL en Cloud SQL

- **Estado:** vigente en el código; el motivo de la elección queda por confirmar (ver TODO).

## Contexto

Las cargas necesitan una base de datos relacional gestionada. Cloud SQL ofrece PostgreSQL y MySQL (y SQL Server). El módulo debe cumplir CMEK, sin IP pública, auditoría y réplica de DR.

## Decisión

**PostgreSQL** (`modules/cloud-sql`, `database_version` por defecto `POSTGRES_18`, validado como `POSTGRES_<n>`):

- Edición `ENTERPRISE`, disco `PD_SSD`, IP privada (`ipv4_enabled = false`) sobre el rango de acceso a servicios privados, `ssl_mode` configurable y copia diaria con recuperación a un punto en el tiempo.
- Banderas de auditoría y registro de PostgreSQL fijadas en el módulo (`cloudsql.enable_pgaudit`, `pgaudit.log`, `log_connections`, `log_statement`, etc.), exigidas por checkov.
- CMEK (`kms_key_id`) y réplica de DR en `us-east4` con su propia llave (`enable_dr_replica`, `dr_kms_key_id`).
- Contraseña del usuario de la aplicación desde Secret Manager con un atributo de solo escritura (`password_wo`), sin pasar por el estado.

## Alternativas

- **MySQL.** <!-- TODO: documentar por qué no se eligió (compatibilidad con las aplicaciones existentes, equipo, funciones). -->
- **SQL Server.** No se usa. <!-- TODO: confirmar si se evaluó. -->
- **Bases de datos no relacionales o administradas de otro tipo (Spanner, AlloyDB).** <!-- TODO: indicar si se evaluaron. -->

## Consecuencias

- Las banderas de seguridad y auditoría del módulo son específicas de PostgreSQL: pasar a MySQL implica reescribirlas y revalidar con checkov.
- Subir de versión mayor (`POSTGRES_<n>`) es un cambio planificado: revisar el plan por reemplazo y la compatibilidad de la réplica.
- `sql_tier` por defecto `db-g1-small` (shared-core, sin SLA); producción usa `db-custom-*`.
- La conexión de servicios privados deja ocupado el peering unos minutos tras un borrado (afecta al destroy de la red).
- **TODO:** motivo funcional de la elección (aplicaciones destino, extensiones necesarias, experiencia del equipo).
