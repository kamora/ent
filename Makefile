# Everyday tasks over the repository's Dart and Flutter projects: the packages, the examples, the landing site, the
# MCP server and the release kit's server (its apps are resolved by tool/release/rehearse.sh, against its own server).
# `make` alone lists them.

PROJECTS := $(patsubst %/pubspec.yaml,%,$(wildcard packages/*/pubspec.yaml examples/*/pubspec.yaml \
	landing/pubspec.yaml mcp/pubspec.yaml tool/release/server/pubspec.yaml))

# What `clean` deletes, wherever it lies under packages/, examples/, landing/, mcp/ and tool/release/: build output and
# caches that the next install or build makes again. The rest of the repository (third_party/, tool/node_modules/,
# tool/reference/, fixtures/) is left as it is.
CLEANED := build .dart_tool .build .swiftpm .gradle .cxx ephemeral
FOUND = find packages examples landing mcp tool/release -type d \
	\( $(foreach name,$(CLEANED),-name $(name) -o) -false \) -prune

.PHONY: help install analyze clean

help:
	@echo "make install  resolve every project's dependencies, as after a clean"
	@echo "make analyze  analyze every project, infos counted as failures (as CI does)"
	@echo "make clean    delete build output and caches: $(CLEANED)"

# A project whose pubspec names the Flutter SDK goes through flutter, any other through dart.
install:
	@for project in $(PROJECTS); do \
		echo "== $$project"; \
		if grep -q "sdk: flutter" $$project/pubspec.yaml; then \
			(cd $$project && flutter pub get) || exit 1; \
		else \
			(cd $$project && dart pub get) || exit 1; \
		fi; \
	done

analyze:
	@for project in $(PROJECTS); do \
		echo "== $$project"; \
		if grep -q "sdk: flutter" $$project/pubspec.yaml; then \
			(cd $$project && flutter analyze --fatal-infos) || exit 1; \
		else \
			(cd $$project && dart analyze --fatal-infos) || exit 1; \
		fi; \
	done

clean:
	@$(FOUND) -print | xargs du -shc 2>/dev/null | tail -1 | sed 's/total/freed/'
	@$(FOUND) -exec rm -rf {} +
