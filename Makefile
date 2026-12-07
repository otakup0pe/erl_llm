ROOT_DIR:=$(shell dirname $(realpath $(lastword $(MAKEFILE_LIST))))

.PHONY: all compile docker-compile local-compile \
        test docker-test local-test local-eunit \
        dialyzer docker-dialyzer local-dialyzer \
        shell docker-shell local-shell lint-secrets \
        lint-secrets-history lint-secrets-tree lint-secrets-staged \
        lint-rebar3-attestation docker-build prepare-build clean

REBAR3 ?= rebar3
export HOST_UID ?= $(shell id -u)
export HOST_GID ?= $(shell id -g)
COMPOSE ?= docker compose -f docker-compose.test.yml
GITLEAKS_IMAGE ?= ghcr.io/gitleaks/gitleaks:v8.30.1@sha256:c00b6bd0aeb3071cbcb79009cb16a60dd9e0a7c60e2be9ab65d25e6bc8abbb7f
GITLEAKS_SOURCE ?= .
GITLEAKS_FLAGS ?=
GITLEAKS_TREE_FLAGS ?=
REBAR3_VERSION ?= 3.28.0
REBAR3_URL = https://github.com/erlang/rebar3/releases/download/$(REBAR3_VERSION)/rebar3

export BUILDX_BUILDER ?= default

all: compile

compile: docker-compile
test: docker-test
dialyzer: docker-dialyzer
shell: docker-shell

prepare-build:
	@mkdir -p _build
	@if [ ! -w _build ]; then \
		echo "ERROR: _build is not writable by $$(id -un)." >&2; \
		echo "Clear the root-owned directory and stale build volume, then re-run." >&2; \
		exit 1; \
	fi

docker-build: prepare-build
	$(COMPOSE) build

docker-compile: docker-build
	$(COMPOSE) run --rm test make local-compile

docker-test: docker-build
	$(COMPOSE) run --rm test

docker-dialyzer: docker-build
	$(COMPOSE) run --rm test make local-dialyzer

docker-shell: docker-build
	$(COMPOSE) run --rm test make local-shell

local-compile:
	$(REBAR3) compile

local-test: local-eunit local-dialyzer
	$(REBAR3) cover

local-eunit:
	$(REBAR3) eunit

local-dialyzer:
	$(REBAR3) dialyzer

local-shell:
	$(REBAR3) shell

lint-secrets: lint-secrets-history lint-secrets-tree

lint-secrets-history:
	docker run --rm \
		--user "$$(id -u):$$(id -g)" \
		--network none \
		--read-only \
		--cap-drop=ALL \
		--tmpfs /tmp:rw,noexec,nosuid,size=16m \
		-v "$(ROOT_DIR):/repo:ro" \
		-w /repo \
		$(GITLEAKS_IMAGE) git $(GITLEAKS_SOURCE) $(GITLEAKS_FLAGS) --redact --no-banner --verbose

lint-secrets-tree:
	docker run --rm \
		--user "$$(id -u):$$(id -g)" \
		--network none \
		--read-only \
		--cap-drop=ALL \
		--tmpfs /tmp:rw,noexec,nosuid,size=16m \
		-v "$(ROOT_DIR):/repo:ro" \
		-w /repo \
		$(GITLEAKS_IMAGE) dir $(GITLEAKS_SOURCE) $(GITLEAKS_TREE_FLAGS) --redact --no-banner --verbose

lint-secrets-staged: GITLEAKS_FLAGS := --pre-commit --staged
lint-secrets-staged: lint-secrets-history

lint-rebar3-attestation:
	@set -e; \
	tmp="$$(mktemp -d)"; \
	trap 'rm -rf "$$tmp"' EXIT; \
	curl -fsSL "$(REBAR3_URL)" -o "$$tmp/rebar3"; \
	gh attestation verify "$$tmp/rebar3" \
		--repo erlang/rebar3 \
		--signer-workflow erlang/rebar3/.github/workflows/publish.yml \
		--deny-self-hosted-runners; \
	sha256sum "$$tmp/rebar3"

clean:
	rm -rf _build
