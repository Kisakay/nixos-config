# Flatpak retire les clés X-* propres à COSMIC (X-CosmicApplet,
# X-HostWaylandDisplay, X-OverflowPriority…) des .desktop qu'il exporte :
# COSMIC ne voit alors pas les applets Flatpak.
#
# cosmic-panel ne reconnaît un applet Flatpak (et ne lui transmet sa socket
# Wayland via --socket=inherit-wayland-socket) que si son .desktop se trouve
# sous ~/.local/share/flatpak ou /var/lib/flatpak. Une copie dans
# ~/.local/share/applications le fait lancer comme une appli native : il
# s'ouvre alors en vraie fenêtre vide. On remplace donc le lien exporté par
# un fichier corrigé, au même endroit.
#
# Seules les installations utilisateur sont traitées : /var/lib/flatpak n'est
# pas modifiable par ce service utilisateur.

marker="X-FlatpakCosmicAppletFix=true"
data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
inst="$data_home/flatpak"
exports="$inst/exports/share/applications"

declare -A wanted=()

# Anciennes copies (versions précédentes du script) : elles masquent les
# exports Flatpak et cassent le lancement des applets.
for f in "$data_home"/applications/*.desktop; do
  [ -e "$f" ] || continue
  if grep -qx "$marker" "$f"; then
    rm -f "$f"
    echo "removed legacy copy $(basename "$f")"
  fi
done

[ -d "$exports" ] || exit 0

for pristine in "$inst"/app/*/current/active/export/share/applications/*.desktop; do
  [ -e "$pristine" ] || continue
  name=$(basename "$pristine")
  appdir="${pristine%/export/share/applications/*}"
  original="$appdir/files/share/applications/$name"
  [ -f "$original" ] || continue
  grep -qx 'X-CosmicApplet=true' "$original" || continue
  wanted[$name]=1

  # Clés X-* de la section [Desktop Entry] d'origine absentes de l'export.
  keys=$(awk '
    FNR == 1 { s = 0 }
    /^\[/ { s = ($0 == "[Desktop Entry]"); next }
    !s || !/^X-/ { next }
    { k = $0; sub(/=.*/, "", k) }
    NR == FNR { have[k] = 1; next }
    k !~ /^X-Flatpak/ && !(k in have)
  ' "$pristine" "$original")

  target="$exports/$name"
  tmp=$(mktemp "$exports/.$name.XXXXXX")
  awk -v keys="$keys" -v marker="$marker" '
    $0 == "[Desktop Entry]" && !done { print; if (keys != "") print keys; print marker; done = 1; next }
    { print }
  ' "$pristine" > "$tmp"
  chmod 644 "$tmp"
  if [ -f "$target" ] && [ ! -L "$target" ] && cmp -s "$tmp" "$target"; then
    rm -f "$tmp"
  else
    mv -f "$tmp" "$target"
    echo "patched $name"
  fi
done

# Fichiers corrigés dont l'applet a été désinstallé ou n'en est plus un :
# on rend la main à Flatpak.
for f in "$exports"/*.desktop; do
  [ -f "$f" ] && [ ! -L "$f" ] || continue
  grep -qx "$marker" "$f" || continue
  name=$(basename "$f")
  [ -n "${wanted[$name]:-}" ] && continue
  app=$(sed -n 's/^X-Flatpak=//p' "$f")
  rm -f "$f"
  link="../../../app/$app/current/active/export/share/applications/$name"
  if [ -n "$app" ] && [ -e "$exports/$link" ]; then
    ln -s "$link" "$f"
    echo "restored $name"
  else
    echo "removed $name"
  fi
done
