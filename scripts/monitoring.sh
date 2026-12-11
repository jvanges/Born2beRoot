#!/bin/bash

export LC_ALL=C

while true; do
	architecture=$(uname -a)
	physical_cpu=$(lscpu | awk -F: '/^Socket\(s\):/ {
		gsub(/[[:space:]]/, "", $2); print $2
	}')
	virtual_cpu=$(nproc)
	memory=$(free -m | awk '/^Mem:/ {
		printf "%d/%dMB (%.2f%%)", $3, $2, $3 / $2 * 100
	}')
	disk=$(df -B1 -x tmpfs -x devtmpfs --total | awk '/^total/ {
		printf "%.2f/%.2fGB (%.2f%%)", $3 / 1e9, $2 / 1e9, $3 / $2 * 100
	}')
	cpu_load=$(vmstat 1 2 | awk 'END {printf "%.1f%%", 100 - $15}')
	last_boot=$(uptime -s | awk '{print $1, substr($2, 1, 5)}')
	if lvs --noheadings -o lv_active 2>/dev/null | grep -qw active; then
		lvm_use="yes"
	else
		lvm_use="no"
	fi
	tcp_connections=$(ss -Ht state established | wc -l)
	users_logged=$(who | awk '{print $1}' | sort -u | wc -l)
	network_interface=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{
		for (i = 1; i <= NF; i++)
			if ($i == "dev") {print $(i + 1); exit}
	}')
	ip_address=$(ip -4 -o addr show dev "$network_interface" 2>/dev/null |
		awk '{split($4, address, "/"); print address[1]; exit}')
	mac_address=$(ip link show dev "$network_interface" 2>/dev/null |
		awk '/link\/ether/ {print $2; exit}')
	sudo_commands=$(awk '/COMMAND=/ {count++} END {print count + 0}' \
		/var/log/sudo/sudo.log 2>/dev/null)
	sudo_commands=${sudo_commands:-0}

	wall <<EOF
#Architecture: ${architecture}
#Physical CPU: ${physical_cpu}
#vCPU: ${virtual_cpu}
#Memory Usage: ${memory}
#Disk Usage: ${disk}
#CPU load: ${cpu_load}
#Last boot: ${last_boot}
#LVM use: ${lvm_use}
#TCP Connections: ${tcp_connections} ESTABLISHED
#User log: ${users_logged}
#Network: IP ${ip_address} (${mac_address})
#Sudo: ${sudo_commands} cmd
EOF
	sleep 600
done
