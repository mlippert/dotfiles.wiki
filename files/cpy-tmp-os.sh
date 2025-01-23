#! /usr/bin/env bash
################################################################################
# cpy-tmp-os.sh                                                                #
################################################################################
#
# This script is for POST the Kubuntu install to a temporary OS partition, so that
# the install can be copied (moved really) to an existing LV partition, because the
# new Ubuntu installer no longer supports installing to an existing LVM partition (very sad).
#
# This script requires that it be edited to set the variables defined at the top
# for the appropriate device paths and LVM names, as well as whether it should
# expect an encrypted LUKS PV partition and/or a separate LV partition for /var.
#
# It runs as 2 parts so configuration files can be updated between part 1 and part 2.
# sudo cpy-tmp-os.sh show-config
# sudo cpy-tmp-os.sh copy
# sudo cpy-tmp-os.sh update-boot
#

# Quick test to see if this script is being sourced
# https://stackoverflow.com/a/28776166/2184226
(return 0 2>/dev/null) && sourced=1 || sourced=0

if [[ $sourced -eq 1 ]]
then
    echo "This script must not be sourced!"
    return 1
fi

################################################################################
# Constants                                                                    #
################################################################################

TMP_OS_DEV=/dev/nvme0n1p5
EFI_DEV=/dev/nvme0n1p1

# If the LVM PV is encrypted we will decrypt it, AND expect an unencrypted boot
# partition to mount at /boot.
ENCR_LVM_DEV=/dev/nvme0n1p4
BOOT_DEV=/dev/nvme0n1p3

# LVM names
VG=vgkubuntu
TGT_ROOT_LV=ku2404_root
TGT_VAR_LV=ku2404_var
OLD_ROOT_LV=ku2204_root

TGT_ROOT_DEV=/dev/mapper/${VG}-${TGT_ROOT_LV}
OLD_ROOT_DEV=/dev/mapper/${VG}-${OLD_ROOT_LV}

TGT_VAR_DEV=/dev/mapper/${VG}-${TGT_VAR_LV}

# parameters for formatting the output to the console
# use like this: echo "Note: ${RED}Highlight this important${RESET} thing."
RESET=`tput -Txterm sgr0`
BOLD=`tput -Txterm bold`
DIM=`tput -Txterm dim`
BLACK=`tput -Txterm setaf 0`
RED=`tput -Txterm setaf 1`
GREEN=`tput -Txterm setaf 2`
YELLOW=`tput -Txterm setaf 3`
BLUE=`tput -Txterm setaf 4`
MAGENTA=`tput -Txterm setaf 5`
CYAN=`tput -Txterm setaf 6`
WHITE=`tput -Txterm setaf 7`

################################################################################
# Command Options and Arguments                                                #
################################################################################
# Initialized to default values
# boolean values (0,1) should be tested using (( ))
#   i.e. bval=1; if ((bval)); then echo true; else echo false; fi # true
LVM_ON_ENCR_PART=0
USE_VAR_PART=0

################################################################################
# Help                                                                         #
################################################################################
Help()
{
    # Display Help
    echo "Copy the fresh install from the temporary partition to the target LVM partition"
    echo
    echo "The intention is that the Kubuntu install is done to a regular existing partition"
    echo "after which (and before rebooting), all of the installed files are copied to the"
    echo "desired LVM logical volume for the OS root."
    echo "As the copied configuration files still reflect the temporary partition they must"
    echo "be modified and the boot files, initramfs and grub, updated."
    echo "This automates as much as is easily done, and assumes that the config files from"
    echo "the previous OS root partition probably contain settings to be copied over."
    echo "The previous OS root partition is therefore mounted so those files can be referenced."
    echo
    echo "This command must be run as root."
    echo
    echo "The 'copy' operation will create a tmp directory and more subdirectories under"
    echo "it where partitions will be mounted. The 'update-boot' operation must be run from"
    echo "the same directory as the 'copy' was run."
    echo
    echo "Syntax: $0 [-h] [-e] [-v] <COMMAND>"
    echo "options:"
    echo "e     The LVM PV partition is encrypted. Decrypt it and mount the boot partition."
    echo "v     There is a separate partition for the target /var. The temp OS /var must be"
    echo "      copied to it, and then /var on the target root must be an empty dir where this"
    echo "      partition gets mounted."
    echo "h     Print this Help."
    echo
    echo "COMMAND must be one of:"
    echo "show-config - Displays the configuration values for devices and LVM names that will be used"
    echo "copy        - STEP 1: Copy and mount the temporary OS to the target partition(s)"
    echo "              Instructions for modifying config files before running 'update-boot' will be shown."
    echo "              -e and -v options MUST be set appropriately, and 'show-config' command"
    echo "              should be run and verified first."
    echo "update-boot - STEP 2: Will chroot to the mounted target root partition and update the"
    echo "              initramfs and grub."
}

################################################################################
# ShowConfig                                                                   #
################################################################################
ShowConfig()
{
    local ACTIVE_CLR=${YELLOW}
    local INACTIVE_CLR=${DIM}${WHITE}
    local ENCR_CLR=${INACTIVE_CLR}
    local VAR_CLR=${INACTIVE_CLR}
    if (( LVM_ON_ENCR_PART )); then ENCR_CLR=${ACTIVE_CLR}; fi
    if (( USE_VAR_PART )); then VAR_CLR=${ACTIVE_CLR}; fi

    # Show the configuration settings
    echo "LVM names:"
    echo "   Volume Group: ${ACTIVE_CLR}${VG}${RESET}"
    echo " New OS root LV: ${ACTIVE_CLR}${TGT_ROOT_LV}${RESET}"
    echo " Old OS root LV: ${ACTIVE_CLR}${OLD_ROOT_LV}${RESET}"
    echo "  New OS var LV: ${VAR_CLR}${TGT_VAR_LV}${RESET}"
    echo
    echo "Device paths:"
    echo " Temporary OS installation device: ${ACTIVE_CLR}${TMP_OS_DEV}${RESET}"
    echo "               New OS root device: ${ACTIVE_CLR}${TGT_ROOT_DEV}${RESET}"
    echo "               Old OS root device: ${ACTIVE_CLR}${OLD_ROOT_DEV}${RESET}"
    echo "                New OS var device: ${VAR_CLR}${TGT_VAR_DEV}${RESET}"
    echo "        LUKS encrypted LVM device: ${ENCR_CLR}${ENCR_LVM_DEV}${RESET}"
    echo "               New OS boot device: ${ENCR_CLR}${BOOT_DEV}${RESET}"
    echo "      EFI System Partition device: ${ACTIVE_CLR}${EFI_DEV}${RESET}"
    echo
    if (( LVM_ON_ENCR_PART ))
        then echo "LVM PV is encrypted and will be decrypted"
        else echo "LVM is not encrypted"
    fi
    if (( USE_VAR_PART ))
        then echo "New OS has a separate partition for /var"
        else echo "New OS keeps /var on the root partition"
    fi
}

################################################################################
# UpdateBoot                                                                   #
################################################################################
UpdateBoot()
{
    # chroot to where the target OS partition is mounted (with all necessary other
    # sub-mounts) then mount a couple more things needed and rebuild the initramfs and grub
    chroot tmp/$TGT_ROOT_LV bash -s <<- EOF
		mount -t proc proc /proc
		mount -t sysfs sys /sys
		mount -t devpts devpts /dev/pts

		update-initramfs -k all -c
		update-grub
	EOF
}

################################################################################
# ParseOptions                                                                 #
################################################################################
ParseOptions()
{
    local OPTIND

    while getopts ":hev" option; do
        case $option in
            e) # The LVM PV is on a LUKS encrypted partition
                LVM_ON_ENCR_PART=1
                ;;
            v) # /var on the target root partion has its own LVM partition
                USE_VAR_PART=1
                ;;
            h) # display Help
                Help
                exit -1
                ;;
            \?) # incorrect option
                echo "Error: Invalid option. Use -h for help."
                exit -1
                ;;
        esac
    done

    # set the OPTION_ARG_CNT so the caller can shift away the processed options
    # shift $OPTION_ARG_CNT
    let OPTION_ARG_CNT=OPTIND-1
}
################################################################################
################################################################################
# Process the input options, validate arguments.                               #
################################################################################
ParseOptions "$@"
shift $OPTION_ARG_CNT

# Test validity of and set required arguments

if [ $# -ne 1 ]; then
    ShowConfig
    echo "${RED}ERROR:${RESET} ${BOLD}One and only one argument is required.${RESET}"
    echo
    Help
    exit -1
fi

# Must be run as root
if [ "$EUID" -ne 0 ]; then
    echo "${RED}ERROR:${RESET} ${BOLD}Must be run as root.${RESET}"
    echo
    Help
    exit -1
fi

# It seems that after the install, the VG isn't always (ever?) available so
# if the LVM pv isn't encrypted (decrypted should make the VG available)
# AND the /dev/mapper links are missing (test for block device), make the VG available.
if ! ((LVM_ON_ENCR_PART)) && [ ! -b "$TGT_ROOT_DEV" ]
then
    echo "${RED}WARNING:${RESET} ${BOLD}Could not find $TGT_ROOT_DEV.${RESET}"
    echo "It seems that sometimes after the install the VG isn't 'available' and so"
    echo "the links in /dev/mapper and /dev/<vg>/ have not been created."
    echo "Attempting to run the command to make the $VG VG available, but exiting"
    echo "rather than continuing, so it can be verified, and then the command can be rerun."
    vgchange --available y $VG
    exit -2
fi

COMMAND=$1

case $COMMAND in
    show-config)
        ShowConfig
        exit 0
        ;;
    copy)
        # fall through as 'copy' is the "main program" below
        ;;
    update-boot)
        UpdateBoot
        exit 0
        ;;
    *)
        echo "${RED}ERROR:${RESET} ${BOLD}'$COMMAND' is an unknown command.${RESET}"
        Help
        exit -1
        ;;
esac


################################################################################
################################################################################
# Main program                                                                 #
################################################################################
################################################################################


echo "unmount the tmp_os partition ($TMP_OS_DEV) where kubuntu was installed"
mount | grep "$TMP_OS_DEV"
umount $TMP_OS_DEV

# If LVM PV is on an encrypted partition, decrypt it
if (( LVM_ON_ENCR_PART ))
then
    echo
    echo "decrypt the encrypted partition ($ENCR_LVM_DEV)"
    cryptsetup --verbose luksOpen $ENCR_LVM_DEV CryptDisk
    ERR=$?
    if (( ERR ))
    then
        echo "cryptsetup failed w/ error code $ERR"
        exit $ERR
    fi

    # sleep for 1 second to let the /dev/mapper VG links be created
    sleep 1

    # verify the VG links exist now
    if [ ! -b "$TGT_ROOT_DEV" ]
    then
        echo "${RED}ERROR:${RESET} ${BOLD}Could not find $TGT_ROOT_DEV.${RESET}"
        echo "sleeping 1 second did not suffice, perhaps the vgchange command will do better?"
        exit -2
    fi
fi

# Block copy the new install to the encrypted LV (**triple check these device names!**)
echo "Block copy the new install on $TMP_OS_DEV to the target root LV $TGT_ROOT_DEV"
dd if=$TMP_OS_DEV of=$TGT_ROOT_DEV bs=4M conv=sync status=progress

# run a fsck on the copied partition
fsck.ext4 -f -v $TGT_ROOT_DEV

# copied fs is smaller than target partition size, expand it to use entire partition
resize2fs $TGT_ROOT_DEV

# Create some mount points and mount the LVs for the new install and for the
# existing install used for reference
sudo -u $SUDO_USER mkdir -p tmp/$TGT_ROOT_LV tmp/$OLD_ROOT_LV
cd tmp
mount $TGT_ROOT_DEV $TGT_ROOT_LV
mount $OLD_ROOT_DEV $OLD_ROOT_LV

# If there is a target var partion move the contents of the new installed /var to that partition and mount it
if (( USE_VAR_PART ))
then
    pushd $TGT_ROOT_LV >/dev/null
    echo "rename installation /var to /var_install"
    mv var var_install
    echo "create a new /var directory as a mount point for the var partition,"
    echo "mount the var partition and copy /var_install to it"
    mkdir var
    mount $TGT_VAR_DEV var
    rsync -a --info=progress2 var_install/ var/
    echo "remove the /var_install directory"
    rm -r var_install
    popd >/dev/null
fi

# These mounts are needed for when the 2nd part 'cpy-tmp-os.sh update-boot' is run
# to update the initramfs and grub.
# So we do them now, even though they aren't needed for updating the config files.
if (( LVM_ON_ENCR_PART ))
then
    mount $BOOT_DEV $TGT_ROOT_LV/boot
fi
mount $EFI_DEV $TGT_ROOT_LV/boot/efi
mount --bind /dev $TGT_ROOT_LV/dev

# The $TGT_ROOT_LV/run/lvm directory may not exist, so check and create it if needed
if [[ ! -d "$TGT_ROOT_LV/run/lvm" ]]
then
    mkdir $TGT_ROOT_LV/run/lvm
fi
mount --bind /run/lvm $TGT_ROOT_LV/run/lvm

if (( LVM_ON_ENCR_PART ))
then
    echo "Copy the /etc/crypttab from the existing $OLD_ROOT_LV to the new $TGT_ROOT_LV"
    cp $OLD_ROOT_LV/etc/crypttab $TGT_ROOT_LV/etc/crypttab
    echo
    echo "!!! You still need to edit the new tmp/$TGT_ROOT_LV/etc/crypttab"
    echo "!!! to change the name of the decrypted device to match what you named it here 'CryptDisk'"
    echo "!!! or open it with the same name the ku2204 boot uses."
    echo "sudo vim $TGT_ROOT_LV/etc/crypttab"
    echo
fi

# Display instructions for the configuration files that need to be updated before
# running the 2nd part 'cpy-tmp-os.sh update-boot'
echo "Edit configuration files /etc/fstab and /detc/default/grub"
echo "and optionally edit users and groups"
echo "useful vim commands:"
echo " set hidden #allow hidden modified buffers"
echo " set mouse=a"
echo " c-W v # split window vertically"
echo " c-W s # split window horizontally"
echo " c-W ^ # split window horizontally and edit alternate file"
echo
echo "fstab needs to use the correct root, /boot, /boot/efi and maybe /var. In addition there"
echo "may be other partitions mounted in the OLD fstab you want to copy over"
echo "sudo vim -O $TGT_ROOT_LV/etc/fstab $OLD_ROOT_LV/etc/fstab"
echo
echo "Optionally edit /etc/passwd and /etc/group"
echo "sudo vim -O $TGT_ROOT_LV/etc/passwd $OLD_ROOT_LV/etc/passwd"
echo "sudo vim -O $TGT_ROOT_LV/etc/group $OLD_ROOT_LV/etc/group"
echo
echo "We want to enable the 'os-prober' despite the potential security risk"
echo "so uncomment or add 'GRUB_DISABLE_OS_PROBER=false' in /etc/default/grub"
echo "sudo vim $TGT_ROOT_LV/etc/default/grub"
echo
