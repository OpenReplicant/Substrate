# Substrate's catalog

Substrate's own parts, one file per entity, in **Backstage's entity format** (`backstage.io/v1alpha1`) (S-176): the
components of the container stack (`gateway`, `decider`, `cascode`), the APIs they provide and consume
(`model-chat`, `anthropic-messages`, `anthropic-api`), the system and its owner. `catalog-info.yaml` here is a
`Location` naming every entity file; the repository's root `catalog-info.yaml` points at it (S-216).

- **Interfaces** are `API` entities: `spec.type` names the protocol (`openapi` for all three) and `spec.definition`
  holds the contract.
- **Annotations** (`substrate.dev/*`): `licence`, `image`, `compose-service`, `decision`, `otel-service`.
- **Morphogen** reads the catalog from the root `catalog-info.yaml` (no Backstage server needed); its settings for
  judged runs here are on the `substrate` system entry (`spec.morphogen`, S-193, S-216).

The catalog checker and the kernel import that used to read these files were removed in the overhaul (S-228); they
are in git history and the tag `v0.1.0-preview.1`. Nothing checks the catalog against `deploy/compose.yaml` now, so
add an entry by hand when a service is added there, and list its file in `catalog-info.yaml`.
