delay() { docker exec "$1" tc qdisc "$2" dev eth0 root netem delay 50ms; }
cleanup() { for n in first-watch-worker2 first-watch-worker3; do delay "$n" del 2>/dev/null || true; done; }
trap cleanup EXIT
trap 'exit 1' INT TERM
cleanup
. ./wide.sh
# Zones b and c are now 50 ms away.
delay first-watch-worker2 add
delay first-watch-worker3 add

echo '# 60 requests from zone a'
ask 60
k patch svc wide -p '{"spec":{"trafficDistribution":"PreferSameZone"}}' >/dev/null
sleep 10
echo
echo '# with trafficDistribution: PreferSameZone'
ask 60
