# runbooks

Runbooks operativos: procedimientos paso a paso para incidentes y tareas recurrentes.

- [conmutacion-dr.md](conmutacion-dr.md): conmutación de DR de prod a `us-east4` (réplica de Cloud SQL, clúster GKE de respaldo, restauración y tráfico), con presupuesto de tiempo contra el RTO de 4 horas.
- [alta-proyecto-aplicacion.md](alta-proyecto-aplicacion.md): alta de un proyecto de servicio para una aplicación (4-projects, Shared VPC, APIs, CMEK).
- [rotacion-llaves.md](rotacion-llaves.md): llaves de KMS, rotación automática y manual, y acceso de servicios nuevos.
- [respuesta-drift.md](respuesta-drift.md): qué hacer cuando el workflow `drift` abre el issue «Drift detectado».
