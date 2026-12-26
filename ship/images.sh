# A second registry that asks for a password. It makes one up when its password
# file does not exist, and prints it.
docker run -d -p 127.0.0.1:5002:5000 --name first-watch-private \
	-e REGISTRY_AUTH=htpasswd -e REGISTRY_AUTH_HTPASSWD_REALM=first-watch \
	-e REGISTRY_AUTH_HTPASSWD_PATH=/auth/htpasswd registry:3 >/dev/null
docker network connect kind first-watch-private
for node in $(kind get nodes --name first-watch); do
	docker exec "$node" mkdir -p /etc/containerd/certs.d/localhost:5002
	echo '[host."http://first-watch-private:5000"]' |
		docker exec -i "$node" cp /dev/stdin /etc/containerd/certs.d/localhost:5002/hosts.toml
done
