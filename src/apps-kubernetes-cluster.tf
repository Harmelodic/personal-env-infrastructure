variable "apps_gke_location" {
  description = "Location of where GKE cluster will be created"
  sensitive   = true
  type        = string
}

# Grant GKE Service Agent access to host project GKE
resource "google_project_iam_member" "gke_service_agent_host_perms" {
  for_each = toset([
    "roles/container.hostServiceAgentUser",
    "roles/compute.networkUser"
  ])

  member  = "serviceAccount:service-${google_project.apps.number}@container-engine-robot.iam.gserviceaccount.com"
  project = google_project.host.project_id
  role    = each.key
}

# Grant GKE Service Agent access to be GKE Service Agent - normally granted when enabling Kubernetes API
resource "google_project_iam_member" "gke_service_agent_apps_perms" {
  # checkov:skip=CKV_GCP_49: TODO Review using project permissions
  for_each = toset([
    "roles/container.serviceAgent"
  ])

  member  = "serviceAccount:service-${google_project.apps.number}@container-engine-robot.iam.gserviceaccount.com"
  project = google_project.apps.project_id
  role    = each.value
}

resource "google_container_cluster" "apps" {
  depends_on = [
    google_project_service.host_apis,
    google_project_service.apps_apis,
    google_project_iam_member.gke_service_agent_host_perms,
    google_project_iam_member.gke_service_agent_apps_perms,
    google_compute_route.main_default_internet_gateway
  ]

  # checkov:skip=CKV_GCP_65: TODO: Review using Google Groups for RBAC
  # checkov:skip=CKV_GCP_20: TODO: Review config for master authorized networks
  # checkov:skip=CKV_GCP_66: TODO: Review need for binary authorization
  # checkov:skip=CKV_GCP_13: TODO: Review need for client credentials
  # checkov:skip=CKV_GCP_61: TODO: Review need for flow logs / intranode visibility
  # checkov:skip=CKV_GCP_69: Node pool is defined elsewhere
  description                 = "GKE Cluster for personal projects"
  deletion_protection         = false # Allow cluster to just be recreated. `apps` workloads should be stateless.
  enable_intranode_visibility = false
  enable_legacy_abac          = false
  enable_shielded_nodes       = true
  enable_tpu                  = false
  initial_node_count          = 0 # No default node pool - instead use Terraform-defined node pool.
  location                    = var.apps_gke_location
  logging_service             = "logging.googleapis.com/kubernetes"
  min_master_version          = "1.36"
  name                        = "apps"
  network                     = google_compute_network.main.id
  project                     = google_project.apps.project_id
  subnetwork                  = google_compute_subnetwork.apps.id

  resource_labels = {
    environment = terraform.workspace
  }

  addons_config {
    horizontal_pod_autoscaling {
      disabled = false
    }

    http_load_balancing {
      disabled = false
    }

    network_policy_config {
      disabled = true
    }
  }

  binary_authorization {
    evaluation_mode = "DISABLED"
  }

  cluster_autoscaling {
    enabled = false
  }

  ip_allocation_policy {
    cluster_secondary_range_name  = local.cluster_secondary_range_name
    services_secondary_range_name = local.services_secondary_range_name
  }

  maintenance_policy {
    daily_maintenance_window {
      start_time = "00:00"
    }
  }

  network_policy {
    # checkov:skip=CKV_GCP_12: TODO: Review network policy disabled
    enabled = false
  }

  private_cluster_config {
    enable_private_endpoint = false
    enable_private_nodes    = true
    master_ipv4_cidr_block  = local.network_cidr.apps_cluster_masters
  }

  release_channel {
    channel = "RAPID"
  }

  workload_identity_config {
    workload_pool = "${google_project.apps.project_id}.svc.id.goog"
  }
}
