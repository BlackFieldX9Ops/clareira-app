#!/bin/sh
# Gera o APK Android da Clareira com Capacitor (app instalável que abre o mesmo app do site).
# Precisa: Node, JDK 21 e Android SDK (platforms;android-36, build-tools;36.0.0) com ANDROID_HOME apontando para ele.
# Uso: sh ferramentas/gerar-apk.sh   → APK em android/app/build/outputs/apk/debug/app-debug.apk
set -e
cd "$(dirname "$0")/.."
npm run build                                  # usa .env.production (Supabase de produção)
[ -d android ] || npx cap add android
npx cap sync android
[ -n "$ANDROID_HOME" ] && echo "sdk.dir=$ANDROID_HOME" > android/local.properties
M=android/app/src/main
# permissões de câmera e microfone (gravar áudio e vídeo no app)
grep -q RECORD_AUDIO $M/AndroidManifest.xml || sed -i 's|    <uses-permission android:name="android.permission.INTERNET" />|    <uses-permission android:name="android.permission.INTERNET" />\n    <uses-permission android:name="android.permission.CAMERA" />\n    <uses-permission android:name="android.permission.RECORD_AUDIO" />\n    <uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS" />|' $M/AndroidManifest.xml
sed -i 's/#FFFFFF/#0F1626/' $M/res/values/ic_launcher_background.xml
sed -i -E 's/versionName "[^"]+"/versionName "0.3.0"/; s/versionCode [0-9]+/versionCode 3/' android/app/build.gradle
# ícones e tela de abertura a partir dos ícones do PWA (precisa de python3 + Pillow)
python3 - <<'PY'
from PIL import Image, ImageDraw
import glob
M=Image.open('public/icones/icone-maskable-512.png').convert('RGBA'); I=Image.open('public/icones/icone-512.png').convert('RGBA'); R='android/app/src/main/res'
for d,f in {'mdpi':1,'hdpi':1.5,'xhdpi':2,'xxhdpi':3,'xxxhdpi':4}.items():
    s=int(48*f); I.resize((s,s),Image.LANCZOS).save(f'{R}/mipmap-{d}/ic_launcher.png')
    r=M.resize((s,s),Image.LANCZOS); m=Image.new('L',(s,s),0); ImageDraw.Draw(m).ellipse((0,0,s-1,s-1),fill=255)
    o=Image.new('RGBA',(s,s),(0,0,0,0)); o.paste(r,(0,0),m); o.save(f'{R}/mipmap-{d}/ic_launcher_round.png')
    M.resize((int(108*f),)*2,Image.LANCZOS).save(f'{R}/mipmap-{d}/ic_launcher_foreground.png')
for p in glob.glob(f'{R}/drawable*/splash.png'):
    w,h=Image.open(p).size; bg=Image.new('RGBA',(w,h),(15,22,38,255)); s=int(min(w,h)*0.32); ic=M.resize((s,s),Image.LANCZOS); bg.paste(ic,((w-s)//2,(h-s)//2),ic); bg.convert('RGB').save(p)
PY
cd android && ./gradlew assembleDebug
