function fish_greeting
    # This PC first — local logs only, answers in ~0.2s
    timeout 2 lpex arch state check
    if test $status -eq 124
        echo " arch state: timed out"
    end

    # Limit to 3s — NFS soft-timeouts can block for minutes if the server is unreachable at boot
    timeout 3 lpex homelab state check
    # Only the timeout itself is a failure — check always exits 0
    if test $status -eq 124
        echo " homelab state: timed out (NFS not yet available?)"
    end
end
