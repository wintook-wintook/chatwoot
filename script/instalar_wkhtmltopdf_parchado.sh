#!/usr/bin/env bash
# Cotizaciones › Formatos — instala wkhtmltopdf con Qt parchado (encabezado y pie por hoja, número de hoja y títulos de
# la tabla en cada hoja: Quotes::Pdf.paged?) JUNTO al de Ubuntu, sin apt: el paquete oficial declara
# «Conflicts: wkhtmltopdf» y, instalado con apt/dpkg, quitaría /usr/bin/wkhtmltopdf.
#
#   sudo bash script/instalar_wkhtmltopdf_parchado.sh
#
# Después, en el .env (o el servicio) de cada instalación que lo use:
#   WKHTMLTOPDF_PATH=/opt/wkhtmltox-0.12.6.1/bin/wkhtmltopdf
# y reiniciar web y worker. Para quitarlo: borrar /opt/wkhtmltox-0.12.6.1 y la variable.
set -euo pipefail

VERSION=0.12.6.1-3
DEB="wkhtmltox_${VERSION}.jammy_amd64.deb"
URL="https://github.com/wkhtmltopdf/packaging/releases/download/${VERSION}/${DEB}"
SHA256=4f723b2691ad8638a9df960e0421d346d7315083e3583a334f33362280ddba15
DEST=${DEST:-/opt/wkhtmltox-0.12.6.1}

if "${DEST}/bin/wkhtmltopdf" --version 2>/dev/null | grep -q 'patched qt'; then
  echo "Ya está: $("${DEST}/bin/wkhtmltopdf" --version)"; exit 0
fi

work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
curl -fsSL -o "$work/$DEB" "$URL"
echo "${SHA256}  $work/$DEB" | sha256sum -c -
dpkg-deb -x "$work/$DEB" "$work/root"
mkdir -p "$DEST"
cp -a "$work/root/usr/local/." "$DEST/"
chown -R root:root "$DEST"; chmod -R a+rX "$DEST"

if ldd "$DEST/bin/wkhtmltopdf" | grep -q 'not found'; then
  echo 'Faltan librerías:'; ldd "$DEST/bin/wkhtmltopdf" | grep 'not found'; exit 1
fi
"$DEST/bin/wkhtmltopdf" --version | grep 'patched qt'
echo "Listo. Pon WKHTMLTOPDF_PATH=$DEST/bin/wkhtmltopdf y reinicia web y worker."
