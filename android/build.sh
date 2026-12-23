#!/usr/bin/env bash
# Builds sicbo.apk from ../index.html with the Debian/Ubuntu Android SDK:
#   apt-get install android-sdk android-sdk-platform-23 dalvik-exchange
# Signing key: android/sicbo.keystore (made on first build if missing).
set -euo pipefail
cd "$(dirname "$0")"
SDK=/usr/lib/android-sdk
BT=$SDK/build-tools/debian
JAR=$(ls $SDK/platforms/*/android.jar | tail -1)
OUT=build; rm -rf $OUT; mkdir -p $OUT/assets $OUT/gen $OUT/obj $OUT/dex

# offline page: local three.js, cannon.js and font instead of CDN links
cp static/* $OUT/assets/
python3 - <<'PY'
import re
s=open('../index.html',encoding='utf8').read()
s=re.sub(r'<script src="https://cdnjs[^"]*/three\.min\.js"></script>','<script src="three.min.js"></script>',s)
s=re.sub(r'<script src="https://cdnjs[^"]*/cannon\.min\.js"></script>','<script src="cannon.min.js"></script>',s)
s=re.sub(r'<link rel="preconnect"[^>]*>\n?','',s)
s=re.sub(r'<link href="https://fonts\.googleapis\.com[^>]*>','<link href="fonts.css" rel="stylesheet">',s)
assert 'cdnjs' not in s and 'googleapis' not in s
open('build/assets/index.html','w',encoding='utf8').write(s)
PY

$BT/aapt package -f -m -J $OUT/gen -M AndroidManifest.xml -S res -A $OUT/assets -I "$JAR" -F $OUT/app.unsigned.apk
javac -nowarn -source 8 -target 8 -bootclasspath "$JAR" -classpath "$JAR" -d $OUT/obj $(find src $OUT/gen -name '*.java') 2>&1 | grep -v 'bootstrap\|JAVA_TOOL\|^warning\|^1 warning\|^Note' || true
$BT/dx --dex --output=$OUT/dex/classes.dex $OUT/obj
(cd $OUT/dex && $BT/aapt add ../app.unsigned.apk classes.dex >/dev/null)
$BT/zipalign -f 4 $OUT/app.unsigned.apk $OUT/app.aligned.apk

if [ ! -f sicbo.keystore ]; then
  keytool -genkeypair -keystore sicbo.keystore -alias sicbo -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass sicbo123 -keypass sicbo123 -dname "CN=Sicbo, O=Sicbo, C=TW" 2>&1 | grep -v JAVA_TOOL || true
fi
$BT/apksigner sign --ks sicbo.keystore --ks-pass pass:sicbo123 --key-pass pass:sicbo123 --out ../sicbo.apk $OUT/app.aligned.apk
$BT/apksigner verify ../sicbo.apk && ls -la ../sicbo.apk
