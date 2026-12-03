output "app_project_ids" {
  description = "ID del proyecto de servicio de cada entorno (dev, qa, prod). Con project_layout = single los tres son banorte-common-lab-app."
  value       = { for e, app in local.env_to_app : e => module.app[app].project_id }
}

output "app_project_numbers" {
  description = "Número del proyecto de servicio de cada entorno (dev, qa, prod)."
  value       = { for e, app in local.env_to_app : e => module.app[app].project_number }
}

output "host_project_ids" {
  description = "Proyecto host de Shared VPC de cada entorno (dev, qa, prod), leído de 1-org."
  value       = { for e, app in local.env_to_app : e => local.apps[app].host }
}

output "kms_service_agents" {
  description = "Agentes de servicio que usan las llaves, por entorno y servicio (serviceAccount:<correo>). Con project_layout = full, 2-security debe darles cryptoKeyEncrypterDecrypter con key_members; con single ya lo tienen sobre el host."
  value = {
    for e, app in local.env_to_app : e => {
      for agent in local.kms_agents : agent => local.agents[app][agent]
    }
  }
}
