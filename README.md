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
#              zones upgrades final (one cluster exists at a time: make down first)
make up        # cluster for variant V (default ship) and a local registry (Docker, kind, kubectl, Helm)
make outputs   # run that variant's experiments and rewrite their saved output
make check     # the same, and fail if any output changed
make test      # the book's includes and links
make down      # remove the cluster and the registry
```

Where it stands is in [STATUS.md](STATUS.md). Code is [MIT](LICENSE); the text in
`doc/` is [CC BY 4.0](LICENSE-docs).
