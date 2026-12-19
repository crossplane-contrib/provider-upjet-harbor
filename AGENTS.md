# Agent instructions

## End-to-end tests

Run local end-to-end tests against one Harbor release: the `HARBOR_VERSION`
set in the [`Makefile`](Makefile). Don't override `HARBOR_VERSION` to repeat a
run on the other releases of the e2e workflow's matrix. The matrix runs in CI,
from a `/test-examples` comment on a pull request.
