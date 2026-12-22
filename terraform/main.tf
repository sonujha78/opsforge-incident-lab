resource "docker_network" "backend" {
  name   = "${var.project}_backend"
  driver = "bridge"

  labels {
    label = "project"
    value = var.project
  }
  labels {
    label = "managed_by"
    value = "terraform"
  }
}

resource "docker_volume" "pgdata" {
  name = "${var.project}_pgdata"

  labels {
    label = "project"
    value = var.project
  }
  labels {
    label = "managed_by"
    value = "terraform"
  }
}

resource "docker_volume" "monitoring" {
  for_each = toset(["prometheus_data", "grafana_data", "loki_data"])
  name     = "${var.project}_${each.key}"

  labels {
    label = "project"
    value = var.project
  }
  labels {
    label = "managed_by"
    value = "terraform"
  }
}
