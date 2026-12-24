# This Source Code Form is subject to the terms of the Mozilla Public
# License, version 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at http://mozilla.org/MPL/2.0/.

GHACCOUNT := johansundell
NAME := angel
VERSION := v1.0.9
# Pushing a v* git tag also publishes the image here (.github/workflows/docker.yml).
IMAGE := ghcr.io/$(GHACCOUNT)/$(NAME)

build:
	go build -ldflags "-X 'main.Version=$(VERSION)'"

compile:
	@rm -rf build/
	@gox -ldflags "-X 'main.Version=$(VERSION)'" \
	-osarch="darwin/amd64" \
	-osarch="linux/amd64" \
	-osarch="linux/arm64" \
	-osarch="windows/amd64" \
	-output "build/{{.Dir}}_$(VERSION)_{{.OS}}_{{.Arch}}/$(NAME)" \
	./...
	@for d in build/*/; do cp THIRD_PARTY_LICENSES.txt "$$d"; done

# Backs up the database with a freshly built binary (angel backup). It reads
# SQLITE_PATH, BACKUP_DIR and RETENTION_DAYS from .env; pass flags with ARGS,
# e.g. make backup ARGS="-dir /srv/backups" or ARGS=-cron-snippet.
backup: build
	./$(NAME) backup $(ARGS)

# Regenerates THIRD_PARTY_LICENSES.txt; run after changing dependencies.
licenses:
	./scripts/third-party-licenses.sh

install:
	go install -ldflags "-X main.Version=$(VERSION)"

# Installs the release tools into $(go env GOPATH)/bin (or GOBIN), which must
# be on PATH for compile, dist and release. go get no longer installs binaries.
deps:
	go install github.com/c4milo/github-release@latest
	go install github.com/mitchellh/gox@latest

dist: compile
	$(eval FILES := $(shell ls build))
	@rm -rf dist && mkdir dist
	@for f in $(FILES); do \
		(cd $(shell pwd)/build/$$f && tar -cvzf ../../dist/$$f.tar.gz *); \
		(cd $(shell pwd)/dist && shasum -a 512 $$f.tar.gz > $$f.sha512); \
		echo $$f; \
	done

docker:
	docker build --build-arg VERSION=$(VERSION) -t $(IMAGE):$(VERSION) -t $(IMAGE):latest .

# Needs a login first: docker login ghcr.io (see the README).
docker-push: docker
	docker push $(IMAGE):$(VERSION)
	docker push $(IMAGE):latest

docker-run:
	VERSION=$(VERSION) docker compose up -d --build

# Uses ./.env and the SQLite database in ./data (see docker-compose.local.yml).
docker-run-local:
	@test -f .env || { echo ".env not found: copy ENV_BASE to .env and fill it in" >&2; exit 1; }
	mkdir -p $${LOCAL_DATA_DIR:-data}
	VERSION=$(VERSION) LOCAL_UID=$$(id -u) LOCAL_GID=$$(id -g) docker compose -f docker-compose.local.yml up -d --build

# Angel behind Caddy with a Let's Encrypt certificate (docker-compose.https.yml).
# Compose stops with a message when DOMAIN is missing from .env. It pulls the
# published image; VERSION in .env picks the tag (latest when unset). make
# exports VERSION when it comes from the shell or the command line. env -u
# drops it, so .env decides.
docker-run-https:
	@test -f .env || { echo ".env not found: copy ENV_BASE to .env, fill it in and set DOMAIN (see README)" >&2; exit 1; }
	env -u VERSION docker compose -f docker-compose.https.yml up -d --pull always

# The same stack with Angel built from this checkout (docker-compose.https.build.yml).
docker-build-https:
	@test -f .env || { echo ".env not found: copy ENV_BASE to .env, fill it in and set DOMAIN (see README)" >&2; exit 1; }
	VERSION=$(VERSION) docker compose -f docker-compose.https.yml -f docker-compose.https.build.yml up -d --build

# The tag this creates makes CI publish the Docker image (.github/workflows/docker.yml).
release: dist
	@latest_tag=$$(git describe --tags `git rev-list --tags --max-count=1`); \
	comparison="$$latest_tag..HEAD"; \
	if [ -z "$$latest_tag" ]; then comparison=""; fi; \
	changelog=$$(git log $$comparison --oneline --no-merges); \
	github-release $(GHACCOUNT)/$(NAME) $(VERSION) "$$(git rev-parse --abbrev-ref HEAD)" "**Changelog**<br/>$$changelog" 'dist/*' && \
	git pull

# Bumps VERSION, runs the tests, commits and pushes to the default branch, and
# runs make release. Usage:
# make bump-release [BUMP=patch|minor|major|vX.Y.Z] [DRY_RUN=1]
bump-release:
	@DRY_RUN=$(DRY_RUN) ./scripts/bump-release.sh $(BUMP)

# Generates PNG icons for the PWA and browser from SVG sources into assets/img/.
icons:
	./scripts/generate-icons.sh

.PHONY: build backup compile licenses install deps dist release docker docker-push docker-run docker-run-local docker-run-https docker-build-https bump-release icons
