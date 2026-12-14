echo START
R=https://cdn.jsdelivr.net/gh/werlk/music-data@main
for A in /opt/music-coin /opt/music-coin-v2; do
[ -d $A ] || continue
mkdir -p $A/videos $A/downloads
for f in user-guide.mp4 user-guide-mobile.mp4 admin-guide.mp4; do
curl -sfL -m 60 -o $A/videos/$f $R/$f && echo OK-video $f || echo FAIL-video $f
done
for f in music-coin-android.apk music-coin-ios-source.zip; do
curl -sfL -m 60 -o $A/downloads/$f $R/$f && echo OK-app $f || echo FAIL-app $f
done
done
echo ALLDONE
