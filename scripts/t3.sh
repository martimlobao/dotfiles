#!/usr/bin/env bash

# Root is $DOTPATH if it exists, otherwise the parent directory of this script
root=$(realpath "${DOTPATH:-$(dirname "$(realpath "$0")")/../}")

# Source the bash_traceback.sh file
source "${root}/bash_traceback.sh"

###############################################################################
# T3 Code server (Linux)                                                      #
###############################################################################
# t3 comes from the agents group. Without linger, systemd stops its service when the last SSH
# session closes.
if [[ $(loginctl show-user "$(id -un)" --property=Linger --value 2>/dev/null || true) != "yes" ]]; then
	sudo loginctl enable-linger "$(id -un)"
fi

# The first time, sign in to T3 Connect (with a URL and code, over SSH) so T3 Code on your other
# devices can reach the host. Later runs leave access as `t3 up` last set it, and only repair a
# service that isn't running, such as a first install that failed to start.
if ! systemctl --user cat t3code.service &>/dev/null; then
	t3 up --connect
elif systemctl --user is-active --quiet t3code.service; then
	echo -e "✅ \033[1;32mThe T3 Code service is already running.\033[0m"
else
	t3 service install
fi
