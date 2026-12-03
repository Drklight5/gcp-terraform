# adr

Architecture Decision Records (ADR) de la landing zone, numerados en orden cronológico. Formato: **contexto, decisión, alternativas, consecuencias**.

| ADR | Decisión |
|---|---|
| [0001](0001-regiones.md) | Regiones: `us-central1` primaria y `us-east4` DR |
| [0002](0002-gke-frente-a-vm.md) | GKE y VM (MIG) conviven; qué se usa para qué |
| [0003](0003-cicd-github-actions.md) | CI/CD: GitHub Actions frente a Cloud Build e Infrastructure Manager |
| [0004](0004-postgresql-frente-a-mysql.md) | PostgreSQL frente a MySQL en Cloud SQL |
| [0005](0005-ncc-frente-a-peering.md) | NCC frente a peering entre hub y spokes |
| [0006](0006-descarte-private-service-connect.md) | Descarte de Private Service Connect |

## Cómo leerlos

Cada ADR distingue lo que **el repositorio demuestra** (código, políticas, pruebas) de lo que falta por documentar. Donde la razón original de una decisión no está en el repositorio se deja un `TODO` en lugar de inventarla; quien tomó la decisión debe completarlo.

Para agregar uno: copiar el formato, numerar con el siguiente número, enlazarlo aquí. Un ADR aceptado no se edita para cambiar la decisión: se escribe uno nuevo que lo reemplaza y se marca el anterior como «Reemplazado por».
