# first-watch

**Read the book:** <https://muratcanozdemir.github.io/first-watch/>

What changes on a managed cloud, learned on your own machine. It follows
[underkube](https://github.com/muratcanozdemir/underkube): finish that first.

No cloud account is needed. Each cloud difference is labelled:

- **Real**: the same component the cloud uses, running locally.
- **Imitated**: a local stand-in that behaves similarly.
- **Described**: cannot be run here; the provider's documentation is linked.

```sh
# V is one of: ship images addresses cilium traffic identity storage scaling
#              zones upgrades access preemption policy evidence final
# names hpa egress reserve webhook (one at a time)
make up        # cluster for variant V (default ship) and a local registry (Docker, kind, kubectl, Helm)
make outputs   # run that variant's experiments and rewrite their saved output
make check     # the same, and fail if any output changed
make exercise  # make its "Change one thing" and check what comes of it (fresh cluster)
make test      # the models, the demos' code, includes and the list of pages
make links     # every external link still answers (needs the network)
make site      # build the book with its demos (needs mdBook)
make down      # remove the cluster and the registry
```

Blocks marked "Try it" run in the browser with
[Pyodide](https://github.com/pyodide/pyodide) (MPL-2.0), which `make site`
downloads; nothing of it is committed.

Code is [MIT](LICENSE); the text in
`doc/` is [CC BY 4.0](LICENSE-docs).
