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
