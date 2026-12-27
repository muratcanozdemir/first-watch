.PHONY: help up down outputs check exercise test links assets site book

# Each variant is a cluster of its own (ship/V.yaml). One exists at a time.
V = ship
EXPERIMENTS_ship = ship no_scheduler
EXPERIMENTS_images = images_secret images_node
EXPERIMENTS_traffic = load_balancer gateway
EXPERIMENTS_identity = identity
EXPERIMENTS_storage = storage binding
EXPERIMENTS_scaling = scaling
EXPERIMENTS_zones = zones lose_zone
EXPERIMENTS_upgrades = upgrade
EXPERIMENTS_access = access
EXPERIMENTS_preemption = preemption
EXPERIMENTS_policy = policy
EXPERIMENTS_evidence = evidence
EXPERIMENTS_final = final
EXPERIMENTS_names = names
EXPERIMENTS_hpa = hpa
EXPERIMENTS_egress = egress
EXPERIMENTS_reserve = reserve
EXPERIMENTS_webhook = webhook
EXPERIMENTS_addresses = addresses
EXPERIMENTS_cilium = addresses_cilium
export KUBECONFIG = $(CURDIR)/.kubeconfig

help: ## list the targets
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | sed 's/:.*## /\t/'

up: ## make the cluster for V, the registry and the app (V=ship)
	sh ship/up.sh $(V)

down: ## remove the cluster and the registry
	-docker rm -f first-watch-cloud
	-docker ps -aq --filter label=io.x-k8s.cloud-provider-kind.cluster=first-watch | xargs -r docker rm -f
	kind delete cluster --name first-watch
	-docker rm -f first-watch-registry first-watch-private

outputs: ## run V's experiments and rewrite their saved output (needs `make up`)
	for n in $(EXPERIMENTS_$(V)); do echo $$n; sh k8s/run.sh $$n >k8s/out/$$n.txt || exit 1; done

check: outputs ## fail if any output differs from what is committed
	git diff --exit-code -- k8s/out

exercise: ## make V's "Change one thing" and check the outcome (needs a fresh `make up`)
	sh tools/exercises.sh $(V)

test: ## the models, the demos' code, includes and links
	python3 -m unittest discover -t . -s tests

links: ## fetch every external link in the book
	python3 tools/links.py

assets: ## fetch what the in-browser demos run on
	sh tools/fetch.sh

site: assets ## build the book, with its demos, into book/
	mdbook build

book: assets ## preview the book (needs mdBook)
	mdbook serve --open
