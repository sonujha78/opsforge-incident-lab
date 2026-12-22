output "network_name" {
  value = docker_network.backend.name
}

output "pgdata_volume" {
  value = docker_volume.pgdata.name
}
