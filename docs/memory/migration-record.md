# Migration Record

## Source

Reviewed read-only: `C:\Users\jinghongjie\Desktop\The-Price-of-Ascension`.
No source project files were modified during the review or migration.

## Adapted

- Global memory index, topic ownership, stable-decision, risk, and acceptance structure.
- Resource-first policy: logical asset IDs, source provenance, licensing, and separation of
  source inventory from runtime assets.
- Godot top-down camera boundaries, data-driven state changes, focused headless smoke
  checks, and separate visual acceptance.
- The generic Pillow background-removal tool, rewritten without project paths or asset use.

## Not Migrated

- Narrative, world, character, debt, combat, localization, and other old project business
  rules because they do not belong to a planar builder.
- Old Godot scenes, scripts, C# settings, plugins, asset manifests, caches, generated files,
  third-party inventories, and Git metadata because they are project-specific or stale.
- `import_pipeline.py`, `unify_sprites.py`, and `rescale_sprites.py` because they contain
  hardcoded old paths or overwrite existing assets.

## Follow-up

Use the [topic index](../MEMORY.md) and [dispatch workflow](../rule/development-workflow.md) for current assignments. The source project remains read-only.
