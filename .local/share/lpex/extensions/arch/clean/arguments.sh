#!/bin/bash

# --- arguments ---
# @desc_short       : Registers CLI arguments for cleaning the package caches.
# @usage            : lpex arch clean [actions] [options]
#
# @actions          : (none)               show sizes, then ask per package manager
#                     --setup              install missing tools, clean after every update
#                     --status             show sizes and automatic cleaning, change nothing
#                     --auto               no questions, only caches above the threshold;
#                                          used by 'arch update', leaves pacman out (root)
# @options          : --only <manager...>  limit the run to these managers
# ==============================================================================
function arguments {
    # One-time configuration of the automatic cleaning
    arg_flag @setup --description "Install missing tools and clean after every update"
    # Read-only overview
    arg_flag @status --description "Show cache sizes and state of the automatic cleaning only"
    # Unattended run after an update
    arg_flag @auto --description "No questions, only caches above the threshold (used by 'arch update')"
    # Subset for a single cache
    arg_value @only --description "Clean only these package managers" --multi \
        --option "pacman # system packages" --option "yay # AUR builds and downloads" \
        --option "npm # node packages" --option "uv # python packages (uv)" \
        --option "pip # python packages (pip)" --option "go # go modules and builds"
}
