.PHONY: help up down outputs check test book

EXPERIMENTS = ship no_scheduler
export KUBECONFIG = $(CURDIR)/.kubeconfig

help: ## list the targets
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | sed 's/:.*## /\t/'

up: ## make the cluster, the registry and the app
	sh ship/up.sh

down: ## remove the cluster and the registry
	kind delete cluster --name first-watch
	-docker rm -f first-watch-registry

outputs: ## run every experiment and rewrite its saved output (needs `make up`)
	for n in $(EXPERIMENTS); do echo $$n; sh k8s/run.sh $$n >k8s/out/$$n.txt || exit 1; done

check: outputs ## fail if any output differs from what is committed
	git diff --exit-code -- k8s/out

test: ## includes and links
	python3 -m unittest discover -t . -s tests

book: ## preview the book (needs mdBook)
	mdbook serve --open
