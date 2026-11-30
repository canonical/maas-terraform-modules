include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  // NOTE: Take note that this source here uses
  // a Git URL instead of a local path.
  //
  // This is because units and stacks are generated
  // as shallow directories when consumed.
  //
  // Assume that a user consuming this unit will exclusively have access
  // to the directory this file is in, and nothing else in this repository.
  source = "git::https://github.com/canonical/charmed-maas-terraform-deployment.git//modules/maas-deploy?ref=${values.version}"
}

dependency "juju_bootstrap" {
  // enabled=false when no juju_bootstrap_path is given, since Terragrunt rejects a null
  // config_path on an enabled dependency.
  enabled     = try(values.juju_bootstrap_path, null) != null
  config_path = try(values.juju_bootstrap_path, null)

  mock_outputs_merge_strategy_with_state = "shallow"

  mock_outputs = {
    juju_cloud = "mock-cloud-name"
    juju_controller = {
      lazy_api_check       = true # Enables stack run plan only when mocks are used. Relies on mock_outputs_merge_strategy_with_state = "shallow"
      controller_addresses = ["https://mock-controller:17070"]
      username             = "mock-username"
      password             = "mock-password"
      ca_certificate       = "mock-ca-cert"
    }
  }
}

dependencies {
  paths = try(values.dependencies, [])
}

locals {
  // Existing model mode is selected when model_uuid is provided; in that mode the
  // model-creation inputs (juju_cloud_name, juju_cloud_region, lxd_project) are
  // not needed. juju_cloud_name itself is resolved in the inputs block below,
  // because dependency outputs cannot be referenced from a locals block.
  existing_model = try(values.model_uuid, null) != null

  optional_inputs = {
    // --- Environment ---
    model_uuid        = try(values.model_uuid, null)
    juju_cloud_region = try(values.juju_cloud_region, null)
    lxd_project       = try(values.lxd_project, null)
    model_config      = try(values.model_config, null)
    path_to_ssh_key   = try(values.path_to_ssh_key, null)

    // --- Machines and constraints ---
    model_constraints       = try(values.model_constraints, null)
    maas_constraints        = try(values.maas_constraints, null)
    postgres_constraints    = try(values.postgres_constraints, null)
    haproxy_constraints     = try(values.haproxy_constraints, null)
    s3_constraints          = try(values.s3_constraints, null)
    zone_list               = try(values.zone_list, null)
    enable_postgres_ha      = try(values.enable_postgres_ha, null)
    enable_maas_ha          = try(values.enable_maas_ha, null)
    enable_haproxy          = try(values.enable_haproxy, null)
    maas_ubuntu_version     = try(values.maas_ubuntu_version, null)
    postgres_ubuntu_version = try(values.postgres_ubuntu_version, null)
    haproxy_ubuntu_version  = try(values.haproxy_ubuntu_version, null)

    // --- Workload: PostgreSQL ---
    charm_postgresql_channel  = try(values.charm_postgresql_channel, null)
    charm_postgresql_revision = try(values.charm_postgresql_revision, null)
    charm_postgresql_config   = try(values.charm_postgresql_config, null)

    // --- Workload: HAProxy ---
    charm_haproxy_channel  = try(values.charm_haproxy_channel, null)
    charm_haproxy_revision = try(values.charm_haproxy_revision, null)
    charm_haproxy_config   = try(values.charm_haproxy_config, null)

    // --- Workload: Keepalived ---
    charm_keepalived_channel  = try(values.charm_keepalived_channel, null)
    charm_keepalived_revision = try(values.charm_keepalived_revision, null)
    charm_keepalived_config   = try(values.charm_keepalived_config, null)

    // --- Workload: MAAS ---
    charm_maas_region_channel  = try(values.charm_maas_region_channel, null)
    charm_maas_region_revision = try(values.charm_maas_region_revision, null)
    charm_maas_region_config   = try(values.charm_maas_region_config, null)

    // --- MAAS Admin configuration ---
    admin_username   = try(values.admin_username, null)
    admin_password   = try(values.admin_password, null)
    admin_email      = try(values.admin_email, null)
    admin_ssh_import = try(values.admin_ssh_import, null)

    // --- MAAS API Configuration ---
    maas_url        = try(values.maas_url, null)
    virtual_ip      = try(values.virtual_ip, null)
    ssl_cert_path   = try(values.ssl_cert_path, null)
    ssl_key_path    = try(values.ssl_key_path, null)
    ssl_cacert_path = try(values.ssl_cacert_path, null)

    // --- External integrations (backup/s3) ---
    enable_backup                = try(values.enable_backup, null)
    charm_s3_integrator_channel  = try(values.charm_s3_integrator_channel, null)
    charm_s3_integrator_revision = try(values.charm_s3_integrator_revision, null)
    charm_s3_integrator_config   = try(values.charm_s3_integrator_config, null)
    s3_ca_chain_file_path        = try(values.s3_ca_chain_file_path, null)
    s3_access_key                = try(values.s3_access_key, null)
    s3_secret_key                = try(values.s3_secret_key, null)
    s3_bucket_postgresql         = try(values.s3_bucket_postgresql, null)
    s3_path_postgresql           = try(values.s3_path_postgresql, null)
    s3_bucket_maas               = try(values.s3_bucket_maas, null)
    s3_path_maas                 = try(values.s3_path_maas, null)
  }
}

inputs = merge(
  {
    // Optional inputs (only passed if defined in the stacks config)
    for k, v in local.optional_inputs :
    k => v
    if v != null
  },
  {
    // --- Dependencies ---
    // coalesce requires both types to match, including the number of fields, 
    // so have lazy_api_check default to false ensures both these match to prevent
    // coalesce type error.
    juju_controller = coalesce(try(merge({ lazy_api_check = false }, values.juju_controller), null), try(dependency.juju_bootstrap.outputs.juju_controller, null))

  },
  # juju_cloud_name is only used in managed model mode. Resolve it from the unit
  # values or the juju_bootstrap dependency (dependency outputs may be referenced
  # here, but not in a locals block). Inject it only when it resolves to a
  # non-empty value; in existing model mode it is omitted so the module does not
  # flag it as an ignored input.
  local.existing_model ? {} : (
    try(coalesce(try(values.juju_cloud_name, null), try(dependency.juju_bootstrap.outputs.juju_cloud, null)), "") != "" ?
    { juju_cloud_name = try(coalesce(try(values.juju_cloud_name, null), try(dependency.juju_bootstrap.outputs.juju_cloud, null)), "") } :
    {}
  ),
)
