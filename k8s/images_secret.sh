. ./registry.sh
# The Pod brings the credential, or nobody does.
pod nosecret Always
k create secret docker-registry private --docker-server=localhost:5002 \
	--docker-username=docker --docker-password="$(password)" >/dev/null
pod secret IfNotPresent 'imagePullSecrets: [{name: private}]'
# The image is on the node now.
pod cached IfNotPresent
k delete pod -l uses=private >/dev/null
