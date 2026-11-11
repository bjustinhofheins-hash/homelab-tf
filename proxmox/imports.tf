# Bring the VMs that were built by hand (qm create) under Terraform without
# rebuilding them. Once imported and `terraform plan` shows no changes, these
# blocks can stay (they're no-ops) or be removed.
import {
  to = proxmox_virtual_environment_vm.ad_dc01
  id = "pve/110"
}

import {
  to = proxmox_virtual_environment_vm.win11_cl01
  id = "pve/120"
}
