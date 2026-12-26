. ./cloud.sh
stop_cloud
k delete svc front --ignore-not-found >/dev/null
apply <<'YAML'
apiVersion: v1
kind: Service
metadata: {name: front}
spec: {type: LoadBalancer, selector: {app: app}, ports: [{port: 80, targetPort: 8080}]}
YAML
sleep 5
echo '# with nobody to make load balancers'
echo "external address: $(k get svc front -o jsonpath='{.status.loadBalancer.ingress[0].ip}')"
start_cloud
k wait svc/front --for=jsonpath='{.status.loadBalancer.ingress[0].ip}' --timeout=180s >/dev/null
ip=$(k get svc front -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
sleep 10

# Which nodes would a load balancer send to? It asks each one.
health() {
	port=$1
	for node in first-watch-worker first-watch-worker2 first-watch-worker3; do
		pods=$(k get pods -l app=app --field-selector "spec.nodeName=$node" -o name | wc -l)
		code=$(docker exec first-watch-control-plane curl -s -o /dev/null -w '%{http_code}' "http://$node:$port/healthz")
		echo "node with $pods Pod(s) of the app: $code"
	done | sort | uniq -c
}
for policy in Cluster Local; do
	k patch svc front -p "{\"spec\":{\"externalTrafficPolicy\":\"$policy\"}}" >/dev/null
	sleep 15
	echo
	echo "# externalTrafficPolicy: $policy"
	echo 'who the Pod sees, over 6 requests:'
	for i in 1 2 3 4 5 6; do request "http://$ip/client"; done | whose | sort -u
	echo 'health checks:'
	if [ "$policy" = Local ]; then
		health "$(k get svc front -o jsonpath='{.spec.healthCheckNodePort}')"
	else
		health 10256
	fi
done
k delete svc front >/dev/null
stop_cloud
