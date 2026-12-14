echo START
R=https://cdn.jsdelivr.net/gh/werlk/music-data@main
for A in /opt/music-coin /opt/music-coin-v2; do
[ -d $A ] || continue
mkdir -p $A/downloads
curl -sfL -m 60 -o $A/downloads/music-coin-android.apk $R/fix.apk && echo OK-APK-fixed || echo FAIL-APK
done
echo APK_DONE
