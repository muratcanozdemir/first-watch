. ./registry.sh
# The node holds the credential and the Pod brings none.
node_login "$(password)"
pod nodecred Always
# The image is on the node now, fetched with the node's own credential.
node_login ''
pod borrower IfNotPresent
node_login "$(password)"
# The registry gets a new password. Nothing tells the node.
docker exec first-watch-private rm /auth/htpasswd
docker restart first-watch-private >/dev/null
sleep 3
pod stale Always
echo "nodecred is still $(k get pod nodecred -o jsonpath='{.status.phase}')"
node_login "$(password)"
pod renewed Always
k delete pod -l uses=private >/dev/null
node_login ''
