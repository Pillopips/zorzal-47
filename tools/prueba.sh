#!/bin/bash
# Prueba la app en el simulador: motor (láminas, exportación, herramientas) y pantallas.
set -x
M=media; mkdir -p $M salida
foto() { curl -sfL --retry 3 "https://picsum.photos/id/$1/$2" -o $M/$3; }
foto 1011 1080/1920 f1.jpg; foto 64 1080/1920 f2.jpg; foto 1015 1080/1920 f3.jpg; foto 1016 1920/1080 f4.jpg; foto 1027 1080/1920 f5.jpg
V="-c:v libx264 -pix_fmt yuv420p -crf 18 -c:a aac -shortest"
Z() { ffmpeg -v error -y -loop 1 -i $M/$1 -f lavfi -i "sine=frequency=$4:sample_rate=44100,volume=0.15" -vf "scale=$5,zoompan=z='1+0.0016*on':x='iw/2-(iw/zoom/2)+$6*sin(on/20)':y='ih/2-(ih/zoom/2)':d=1:s=$5:fps=30" -t $3 $V $M/$2; }
Z f1.jpg v1.mp4 6 300 1080x1920 30; Z f3.jpg v2.mp4 8 420 1080x1920 60; Z f5.jpg v3h.mp4 5 500 1080x1920 40
# v3 lleva giro como los vídeos del iPhone
ffmpeg -v error -y -i $M/v3h.mp4 -vf transpose=2 -c:v libx264 -pix_fmt yuv420p -crf 18 -c:a copy $M/v3t.mov; ffmpeg -v error -y -display_rotation -90 -i $M/v3t.mov -c copy $M/v3.mov
ffmpeg -v error -y -f lavfi -i color=0x1abf33:s=1080x1920 -i $M/f5.jpg -filter_complex "[1]scale=700:-1[a];[0][a]overlay=190:500" -frames:v 1 $M/verde.jpg
say -v Mónica -o v.aiff "Hola. Hoy vamos a probar los subtítulos. [[slnc 1500]] Y también quitamos los silencios largos." || say -o v.aiff "Hello. Testing one two three. [[slnc 1500]] And again after a pause."
ffmpeg -v error -y -i v.aiff -f lavfi -i "anoisesrc=a=0.012:c=pink" -filter_complex "[0]apad=pad_dur=0.5[a];[a][1]amix=duration=first:normalize=0" -c:a aac $M/voz.m4a
cp tools/prueba/musica.m4a $M/
# Un paisaje quieto con temblor de mano fingido, girado como los vídeos del iPhone
ffmpeg -v error -y -loop 1 -i $M/f1.jpg -t 4 -vf "scale=1300:2310,rotate='0.02*sin(n*0.9)+0.012*sin(n*2.3)':ow=iw:oh=ih,crop=1080:1920:'110+34*sin(n*1.1)+20*sin(n*2.7)':'195+30*sin(n*1.7)+18*cos(n*2.9)',fps=30,transpose=2" -c:v libx264 -pix_fmt yuv420p -crf 14 -an $M/tt.mp4 && ffmpeg -v error -y -display_rotation -90 -i $M/tt.mp4 -c copy $M/tiembla.mp4; rm -f $M/tt.mp4
# Un kickflip de verdad grabado a 240: uno de cada ocho fotogramas hace de vídeo a 30, y los demás sirven para comparar la cámara lenta fluida
curl -sfL --retry 3 -o $M/truco240.mov https://raw.githubusercontent.com/LightningDrop/SkateboardML/master/Tricks/Kickflip/Kickflip67.mov && ffmpeg -v error -y -i $M/truco240.mov -an -vf "select='not(mod(n,8))',setpts=N/30/TB" -r 30 -c:v libx264 -pix_fmt yuv420p -crf 12 $M/truco.mp4
[ -n "$SOLO_MEDIOS" ] && exit 0
APP=build/Build/Products/Release-iphonesimulator/Zorzal.app; B=com.pillopips.zorzal47
D=$(xcrun simctl list devices available | grep -E "iPhone 16 Pro \(" | head -1 | grep -oE "[0-9A-F-]{36}"); [ -z "$D" ] && D=$(xcrun simctl list devices available | grep -E "iPhone" | head -1 | grep -oE "[0-9A-F-]{36}")
xcrun simctl boot $D; xcrun simctl bootstatus $D -b
xcrun simctl status_bar $D override --time 9:41 --batteryState charged --batteryLevel 100
xcrun simctl install $D $APP
C=$(xcrun simctl get_app_container $D $B data); mkdir -p $C/Documents/prueba; cp $M/*.{jpg,mp4,mov,m4a} $C/Documents/prueba/
SIMCTL_CHILD_PRUEBA=motor xcrun simctl launch --console-pty $D $B > consola.txt 2>&1 &
PID=$!
for i in $(seq 1 330); do [ -f $C/Documents/salida/fin ] && break; sleep 2; kill -0 $PID 2>/dev/null || break; done
grep -vE "^\s*$" consola.txt | grep -E "KERNEL|PRUEBA|MONTAJE|rror|atal" | head -80 | cut -c1-300
cp -R $C/Documents/salida/* salida/; cp consola.txt salida/; ls ~/Library/Logs/DiagnosticReports 2>/dev/null; cp ~/Library/Logs/DiagnosticReports/Zorzal* salida/ 2>/dev/null
cp $M/f1.jpg $M/f2.jpg $M/f3.jpg $M/f5.jpg salida/
xcrun simctl terminate $D $B; kill $PID
E=salida/export1080.mp4
if [ -f $E ]; then ffmpeg -v error -y -i $E -vf "fps=2.2,scale=216:-1,tile=10x4" -frames:v 1 salida/export.jpg; ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,color_space,color_transfer,nb_frames,duration $E | tee salida/export.txt; ffmpeg -v error -y -i $E -lavfi showwavespic=s=1400x200 -frames:v 1 salida/onda.png; ffmpeg -v error -y -i $E -c:v libx264 -crf 27 -vf scale=540:-2 salida/export540.mp4; rm $E; fi
unzip -t salida/copia.zip | tail -2; mkdir -p re && (cd re && unzip -qo ../salida/copia.zip && zip -qr ../re.zip .); cp re.zip $C/Documents/prueba/; rm -f salida/copia.zip
for f in invertido silueta-persona silueta-objeto; do [ -f salida/$f.mov ] && ffmpeg -v error -y -i salida/$f.mov -vf "fps=2,scale=160:-1,tile=8x1" -frames:v 1 salida/$f.jpg; rm -f salida/$f.mov; done
pant() { n=$1; shift; env "$@" SIMCTL_CHILD_PRUEBA=${P:-ui} xcrun simctl launch --terminate-running-process $D $B >/dev/null; sleep ${W:-6}; xcrun simctl io $D screenshot --type=jpeg salida/ui-$n.jpg 2>/dev/null; }
P=copia2 W=12 pant 00-copia A=1; cat $C/Documents/salida/copia2.txt
P=casa W=5 pant 00-proyectos A=1
W=12 pant 01-editor A=1
pant 02-clip SIMCTL_CHILD_SEL=main; pant 03-velocidad SIMCTL_CHILD_SEL=main SIMCTL_CHILD_N=1 SIMCTL_CHILD_PANEL=speed SIMCTL_CHILD_T=5
pant 04-pelicula SIMCTL_CHILD_PANEL=layerFilm SIMCTL_CHILD_T=5; W=22 pant 04b-efectos SIMCTL_CHILD_SEL=main SIMCTL_CHILD_N=1 SIMCTL_CHILD_PANEL=film SIMCTL_CHILD_T=5; pant 05-transicion SIMCTL_CHILD_SEL=trans SIMCTL_CHILD_PANEL=transition SIMCTL_CHILD_T=3.6
pant 06-texto SIMCTL_CHILD_SEL=text SIMCTL_CHILD_PANEL=textEdit; pant 07-subs SIMCTL_CHILD_SEL=cap SIMCTL_CHILD_PANEL=captionStyle
pant 08-ajustes SIMCTL_CHILD_SEL=main SIMCTL_CHILD_PANEL=adjust; pant 09-filtros SIMCTL_CHILD_SEL=main SIMCTL_CHILD_PANEL=filters
pant 10-audio SIMCTL_CHILD_SEL=audio SIMCTL_CHILD_PANEL=beats; pant 11-mascara SIMCTL_CHILD_SEL=overlay SIMCTL_CHILD_PANEL=mask
pant 12-fondo SIMCTL_CHILD_SEL=main SIMCTL_CHILD_PANEL=cutout; pant 13-subtitulos SIMCTL_CHILD_PANEL=captions; pant 14-formato SIMCTL_CHILD_PANEL=canvas
pant 15-anim SIMCTL_CHILD_SEL=overlay SIMCTL_CHILD_PANEL=anim; pant 16-play SIMCTL_CHILD_PLAY=1; pant 18-looks SIMCTL_CHILD_SEL=main SIMCTL_CHILD_PANEL=looks; pant 17-sonidos SIMCTL_CHILD_PANEL=sfx; pant 19-papelera SIMCTL_CHILD_PAPELERA=0; pant 19b-papelera SIMCTL_CHILD_PAPELERA=1
xcrun simctl terminate $D $B
# Con los dedos (los vídeos de prueba siguen dentro de la app)
xcodebuild test-without-building -project App/Zorzal.xcodeproj -scheme Toques -destination "id=$D" -derivedDataPath build -resultBundlePath toques.xcresult CODE_SIGNING_ALLOWED=NO > toques.txt 2>&1
grep -E "Test Case|error:|crash" toques.txt | cut -c1-250 | tee salida/toques.txt
mkdir at && xcrun xcresulttool export attachments --path toques.xcresult --output-path at > /dev/null 2>&1
python3 - <<'P'
import json,shutil
for t in json.load(open('at/manifest.json')):
    for a in t['attachments']:
        n=a.get('suggestedHumanReadableName','x').split('_')[0]; shutil.copy('at/'+a['exportedFileName'],'salida/ui-t-'+n+'.png')
P
cp ~/Library/Logs/DiagnosticReports/Zorzal* salida/ 2>/dev/null
for f in salida/ui-t-*.png; do ffmpeg -v error -y -i $f -q:v 3 ${f%.png}.jpg; rm $f; done
cd salida; for f in ui-*.jpg; do ffmpeg -v error -y -i $f -vf scale=603:-1 -q:v 3 s-$f && mv s-$f $f; done; ls -la
