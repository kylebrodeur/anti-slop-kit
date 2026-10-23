# Consumer config for anti-slop

Generic rules are owned by the family; consumer-owned groups and network rules are configured per-repo.

## `oxlint.config.ts` wiring

```ts
import antiSlop from "./tools/oxlint/anti-slop/index.ts";
import acmeOverlay from "./overlays/acme/index.ts";
import { defineConfig } from "oxlint";

export default defineConfig({
  jsPlugins: [
    { name: "anti-slop", specifier: "./tools/oxlint/anti-slop/index.ts" },
    { name: "anti-slop-acme", specifier: "./overlays/acme/index.ts" },
  ],
  // ...
});
```

## Overlay selection

`overlaysDir` (string, default `"overlays"`) overrides the overlay root when the default collides with another tool.

## Network-boundary rule

```ts
"anti-slop/no-unwrapped-network-hosts": ["error", {
  hosts: ["api.example.com", "*.example.com"],
  allowedImports: ["@your-org/provider-client"],
}]
```

`hosts` are host substrings or minimatch globs; `allowedImports` are import specifiers or path prefixes. File passes when it imports from any `allowedImports` entry. Rule is `off` by family default; consumers enable with their own hosts and imports. See `docs/how-to.md`.
