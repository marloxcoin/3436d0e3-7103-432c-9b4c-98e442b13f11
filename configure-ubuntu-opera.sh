#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
exec > >(tee -a /var/log/opera-developer-setup.log) 2>&1

user=devuser
home="/home/$user"
apt-get update
printf '%s\n' 'lightdm shared/default-x-display-manager select lightdm' | debconf-set-selections
apt-get install -y --no-install-recommends xfce4 xfce4-terminal lightdm lightdm-gtk-greeter dbus-x11 xserver-xorg-core xserver-xorg-input-libinput xserver-xorg-video-vmware xauth desktop-file-utils network-manager fonts-liberation ca-certificates curl gnupg xdg-utils ufw virtualbox-guest-utils virtualbox-guest-x11
systemctl enable lightdm NetworkManager
systemctl set-default graphical.target
systemctl enable --now virtualbox-guest-utils
key="$(mktemp)"
trap 'rm -f "$key"' EXIT
curl --fail --location --retry 3 https://deb.opera.com/archive.key -o "$key"
fingerprint="$(gpg --show-keys --with-colons "$key" | awk -F: '$1 == "fpr" {print $10; exit}')"
if [ "$fingerprint" != "6C86BE214648376680CA957B11EE8C00B693A745" ]; then
    echo 'Opera signing key changed; refusing to install an unverified key.'
    exit 1
fi
gpg --batch --yes --dearmor --output /usr/share/keyrings/opera-browser.gpg "$key"
chmod 644 /usr/share/keyrings/opera-browser.gpg
printf '%s\n' 'deb [signed-by=/usr/share/keyrings/opera-browser.gpg] https://deb.opera.com/opera-stable/ stable non-free' > /etc/apt/sources.list.d/opera-archive.list
printf '%s\n' 'opera-stable opera-stable/add-deb-source boolean false' | debconf-set-selections
apt-get update
apt-get install -y opera-stable

install -d -o "$user" -g "$user" "$home/.config/opera" "$home/.config/xfce4" "$home/.local/share/applications" "$home/Desktop"
printf '%s\n' 'WebBrowser=opera' > "$home/.config/xfce4/helpers.rc"
cat > "$home/.config/mimeapps.list" <<'EOF'
[Default Applications]
x-scheme-handler/http=opera.desktop
x-scheme-handler/https=opera.desktop
text/html=opera.desktop
application/xhtml+xml=opera.desktop
EOF
if [ ! -f "$home/.config/opera/Preferences" ]; then
    cat > "$home/.config/opera/Preferences" <<'EOF'
{"session":{"restore_on_startup":4,"startup_urls":["https://duckduckgo.com/","https://portal.cdp.coinbase.com/"]}}
EOF
fi
cp /usr/share/applications/opera.desktop "$home/.local/share/applications/opera.desktop"
sed -i 's|^Exec=.*|Exec=opera --auto-open-devtools-for-tabs %U|' "$home/.local/share/applications/opera.desktop"
cat > "$home/Desktop/Opera Developer.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Opera Developer
Comment=Developer tools for local inspection; normal website permissions apply
Exec=opera --auto-open-devtools-for-tabs --new-window https://duckduckgo.com/ https://portal.cdp.coinbase.com/
Icon=opera
Terminal=false
EOF
chown -R "$user:$user" "$home/.config/opera" "$home/.local/share/applications"
chown "$user:$user" "$home/.config/xfce4/helpers.rc"
chown "$user:$user" "$home/.config/mimeapps.list" "$home/Desktop/Opera Developer.desktop"
chmod 700 "$home/Desktop/Opera Developer.desktop"
update-desktop-database "$home/.local/share/applications"
passwd -l root
ufw default deny incoming
ufw default allow outgoing
ufw --force enable
systemctl disable --now ssh
runuser -u "$user" -- env HOME="$home" opera --version
runuser -u "$user" -- env HOME="$home" xdg-mime query default x-scheme-handler/https
touch /var/lib/opera-developer-setup-complete
systemctl start lightdm
