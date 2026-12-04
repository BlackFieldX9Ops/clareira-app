#!/bin/sh
# Gera o APK Android da Clareira com Capacitor (app instalável que abre o mesmo app do site).
# Precisa: Node, JDK 21 e Android SDK (platforms;android-36, build-tools;36.0.0) com ANDROID_HOME apontando para ele.
# Uso: sh ferramentas/gerar-apk.sh   → APK em android/app/build/outputs/apk/debug/app-debug.apk
set -e
cd "$(dirname "$0")/.."
# FCM (push no Android): coloque o google-services.json do Firebase na raiz do projeto (ele NÃO vai para o Git)
if [ -f google-services.json ]; then export VITE_FCM=1; echo "google-services.json encontrado: APK com push (FCM)"; else echo "sem google-services.json: APK sem push nativo"; fi
npm run build                                  # usa .env.production (Supabase de produção)
[ -d android ] || npx cap add android
npx cap sync android
[ -n "$ANDROID_HOME" ] && echo "sdk.dir=$ANDROID_HOME" > android/local.properties
M=android/app/src/main
# permissões de câmera e microfone (gravar áudio e vídeo no app)
grep -q RECORD_AUDIO $M/AndroidManifest.xml || sed -i 's|    <uses-permission android:name="android.permission.INTERNET" />|    <uses-permission android:name="android.permission.INTERNET" />\n    <uses-permission android:name="android.permission.CAMERA" />\n    <uses-permission android:name="android.permission.RECORD_AUDIO" />\n    <uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS" />|' $M/AndroidManifest.xml
sed -i 's/#FFFFFF/#1E6BFF/; s/#0F1626/#1E6BFF/' $M/res/values/ic_launcher_background.xml
sed -i -E 's/versionName "[^"]+"/versionName "0.6.0"/; s/versionCode [0-9]+/versionCode 6/' android/app/build.gradle
# notificações (Android 13+) e volta do login com Google (br.clareira.app://entrar)
grep -q POST_NOTIFICATIONS $M/AndroidManifest.xml || sed -i 's|    <uses-permission android:name="android.permission.INTERNET" />|    <uses-permission android:name="android.permission.INTERNET" />\n    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />|' $M/AndroidManifest.xml
grep -q 'android:scheme="br.clareira.app"' $M/AndroidManifest.xml || python3 - <<'PY'
p='android/app/src/main/AndroidManifest.xml'; s=open(p).read()
f="""            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="br.clareira.app" android:host="entrar" />
            </intent-filter>
"""
i=s.index('</activity>'); s=s[:i]+f+'        '+s[i:].lstrip(); open(p,'w').write(s)
PY
# FCM: o build.gradle do Capacitor liga o plugin do Google sozinho quando android/app/google-services.json existe
if [ -f google-services.json ]; then cp google-services.json android/app/google-services.json; else rm -f android/app/google-services.json; fi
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
# tela de abertura: mesma arte da abertura do app (folha + Clareira + slogan, azul), recortada para cada tamanho
SP=Image.open('public/icones/splash-1080x1920.png').convert('RGB')
for p in glob.glob(f'{R}/drawable*/splash.png'):
    w,h=Image.open(p).size; e=max(w/SP.width,h/SP.height); r=SP.resize((round(SP.width*e),round(SP.height*e)),Image.LANCZOS)
    x=(r.width-w)//2; y=(r.height-h)//2; r.crop((x,y,x+w,y+h)).save(p)
PY
cd android && ./gradlew assembleDebug
