Set up partitions and mounts
- /
- /var
- /data
- /userdata
- /home/[user]/Projects

```sh
cd /userdata
sudo mkdir mjl
sudo chown mjl:mjl mjl
cd mjl
git clone https://github/mlippert/dotfile.git
# read README.md (ocular is a good choice)
okular ansible/README.md &
sudo add-apt-repository ppa:deadsnakes/ppa
sudo apt install make python3.10 python3.10-venv
cd ansible
make install VER=3.10
snap list
# remove firefox snap so we can install it from ppa
sudo snap remove --purge firefox
sudo snap remove --purge gtk-common-themes
sudo snap remove --purge gnome-3-38-2004
sudo snap remove --purge core20
sudo snap remove --purge bare
. activate
ansible-playbook mjl-user.yml --ask-become-pass --check
# should get partway through before failing because it isn't actually installing anything
ansible-playbook mjl-user.yml --ask-become-pass

```