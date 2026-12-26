PREFIX ?= /usr
DESTDIR ?=

.PHONY: install test check

install:
	install -Dm755 aur-secrets "$(DESTDIR)$(PREFIX)/bin/aur-secrets"
	install -Dm644 runtime/lib/lib-frase.sh "$(DESTDIR)$(PREFIX)/lib/aur-secrets/lib/lib-frase.sh"
	install -Dm644 runtime/lib/paths.sh "$(DESTDIR)$(PREFIX)/lib/aur-secrets/lib/paths.sh"
	install -Dm755 runtime/scripts/lock.sh "$(DESTDIR)$(PREFIX)/lib/aur-secrets/scripts/lock.sh"
	install -Dm755 runtime/scripts/test.sh "$(DESTDIR)$(PREFIX)/lib/aur-secrets/scripts/test.sh"
	install -Dm755 runtime/scripts/unlock.sh "$(DESTDIR)$(PREFIX)/lib/aur-secrets/scripts/unlock.sh"
	install -Dm755 runtime/scripts/rotate.sh "$(DESTDIR)$(PREFIX)/lib/aur-secrets/scripts/rotate.sh"
	install -Dm755 runtime/scripts/sync-gpg.sh "$(DESTDIR)$(PREFIX)/lib/aur-secrets/scripts/sync-gpg.sh"

test:
	bash tests/test-lock-test-unlock.sh
	bash tests/test-rotate-safeguards.sh
	bash tests/test-sync-gpg.sh

check:
	bash -n aur-secrets runtime/lib/*.sh runtime/scripts/*.sh tests/*.sh
	@if command -v shellcheck >/dev/null 2>&1; then \
	  shellcheck -x -e SC1091,SC2015,SC2154 aur-secrets runtime/lib/*.sh runtime/scripts/*.sh tests/*.sh; \
	fi
