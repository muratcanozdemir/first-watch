# Before you start

This book assumes you have finished
[underkube](https://muratcanozdemir.github.io/underkube/). It does not explain
again what a Pod, a Service or a controller is. It asks what changes when
someone else runs the cluster.

You run everything locally, so each cloud difference carries a label:

| Label | Meaning |
|---|---|
| Real | the same component the cloud uses, running here |
| Imitated | a local stand-in that behaves similarly |
| Described | cannot be run here; taken from the provider's documentation |

Nothing in this book has been run on a real cloud.
