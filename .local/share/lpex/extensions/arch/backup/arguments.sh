#!/bin/bash

# --- arguments ---
# @desc_short       : Registers CLI arguments for saving the settings of this PC.
# @usage            : lpex arch backup [actions]
#
# @actions          : (none)     save now
#                     --setup    install and enable the daily user timer
#                     --status   list the saved archives and the timer, change nothing
# ==============================================================================
function arguments {
    # One-time configuration of the automatic run
    arg_flag @setup --description "Save every day automatically (user timer)"
    # Read-only overview
    arg_flag @status --description "List the saved archives and the state of the timer only"
}
