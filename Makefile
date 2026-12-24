LUA ?= lua
PREFIX ?= /usr/local
.PHONY: all test verify package install uninstall clean
all: verify package
verify:
	LUA=$(LUA) ./scripts/verify.sh
test: verify
package:
	./scripts/package.sh
install:
	PREFIX='$(PREFIX)' ./scripts/install-local.sh
uninstall:
	PREFIX='$(PREFIX)' ./scripts/uninstall-local.sh
clean:
	rm -rf dist
