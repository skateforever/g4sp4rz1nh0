#!/bin/bash
##################################################################
# This function will display info, ok and error messages         #
#                                                                #
# This file is an essential part of g4sp4rz1nh0's execution!     #
# And is responsible to get the functions:                       #
#                                                                #
#   * message_info                                               #
#   * message_ok                                                 #
#   * message_error                                              #
#                                                                #
##################################################################

message_info(){
    echo -e "${yellow}$(date +"%d/%m/%Y %H:%M")${reset} ${red}>>${reset} $*"
}

message_ok(){
    echo -e "${yellow}$(date +"%d/%m/%Y %H:%M")${reset} ${red}>>${reset} ${green}$*${reset}"
}

message_error(){
    echo -e "${yellow}$(date +"%d/%m/%Y %H:%M")${reset} ${red}>>${reset} ${red}$*${reset}"
}
