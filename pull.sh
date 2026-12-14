echo START
R=https://raw.githubusercontent.com/werlk/music-data/main
for A in /opt/music-coin /opt/music-coin-v2; do
[ -d $A ] || continue
mkdir -p $A/videos $A/downloads
for f in user-guide.mp4 user-guide-mobile.mp4 admin-guide.mp4; do
curl -sfL -m 45 -o $A/videos/$f $R/$f && echo OK $f || echo FAIL $f
done
for f in music-coin-android.apk music-coin-ios-source.zip; do
curl -sfL -m 45 -o $A/downloads/$f $R/$f && echo OK $f || echo FAIL $f
done
done
echo ALLDONE
