terraform {
  required_version = ">= 1.4.0"
  required_providers {
    hcloud = {
      source  = "hetznercloud/hcloud"
      version = "~> 1.45"
    }
  }
}

# Token comes from the HCLOUD_TOKEN environment variable (never commit it).
provider "hcloud" {}
