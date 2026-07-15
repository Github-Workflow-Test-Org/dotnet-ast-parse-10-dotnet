# proto-definitions

A centralized repository for **Protocol Buffer (protobuf) schemas** used across the organization. This repository is designed to be integrated as a **Git submodule** into other projects that require these schema definitions.

## Overview

This repository contains `.proto` files that define message schemas and service interfaces for use with:
- **Protocol Buffers** - Efficient data serialization format
- **gRPC** - High-performance RPC framework
- **Multiple language targets** - Including .NET/C#, C++, Go, Python, Java, and others

## Usage as a Git Submodule

### Adding to Your Project
To add this repository as a submodule to your project:

```bash
git submodule add https://gitlab.laputa.veracode.io/static/schema/proto-definitions.git proto-definitions
```

### Cloning a Project with Submodules

When cloning a project that uses this repository as a submodule:
```bash
git clone --recurse-submodules <your-project-url>
```

If you've already cloned without submodules, to fetch them use:
```bash
git submodule update --init --recursive
```

### Updating Submodule References

To fetch the latest changes from this repository, use:
```bash
git submodule update --remote
```

## Contributing

When adding new proto definitions:

1. Follow Protocol Buffer naming conventions
2. Include clear comments and documentation in `.proto` files
3. Submit changes via merge request for review

## Requirements

- **protoc** - Protocol Buffer compiler (v3.0+)
- Language-specific plugins (e.g., `protoc-gen-go`, `protoc-gen-csharp`)

## Related Documentation

- [Protocol Buffers Documentation](https://developers.google.com/protocol-buffers)
- [gRPC Documentation](https://grpc.io/docs/)
