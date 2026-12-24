#!/bin/bash
#############################################################
# Expect script body for TOR NEWNYM (new circuit)           #
#                                                           #
# This file is an essential part of g4sp4rz1nh0's execution!#
# And is responsible to get the functions:                  #
#                                                           #
#   * tor_expect_body                                       #
#                                                           #
#############################################################

# tor_expect_body — prints the expect script that authenticates on the TOR
# ControlPort and sends "signal NEWNYM". Relies on the runtime globals
# tor_expect_control_port and rand_pass (plaintext control password), both
# set by create_tor_expect_script() in functions/tor.sh.
tor_expect_body(){
cat <<EOF
#!/usr/bin/expect -f
spawn telnet 127.0.0.1 ${tor_expect_control_port}
expect "Escape character is '^]'."
send "AUTHENTICATE \\"${rand_pass}\\"\\r"
expect "250 OK"
send "signal NEWNYM\\r"
expect "250 OK"
send "quit\\r"
EOF
}
