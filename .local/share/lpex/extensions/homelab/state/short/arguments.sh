#!/bin/bash

# --- arguments ---
# @desc_short       : Registers CLI arguments for the status overview submodule.
# @usage            : lpex homelab status overview [--detail]
#
# (no flags)  → compact one-pager (default)
# --detail    → detailed status with full per-device information
# --no-header → compact one-pager without the HOMELAB STATUS header
# ==============================================================================
function arguments {
    arg_flag @detail --description "Detailed status with full per-device information"
    # Header off — e.g. when embedded in another output
    arg_flag @no_header --description "Hide the HOMELAB STATUS header"
}
