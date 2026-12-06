/// Pinned Node.js tarballs that clab unpacks into a workspace rootfs.
///
/// Layout mirrors `rootfs_catalog.dart`: a const table of vendor archives plus
/// the sha256 the vendor publishes for that exact file, and a lookup keyed by
/// (libc, arch). Checksums were copied from the vendor SHASUMS256.txt files:
///
/// * glibc builds (Debian/Ubuntu rootfs):
///   https://nodejs.org/dist/v22.23.5/SHASUMS256.txt
/// * musl builds (Alpine rootfs):
///   https://unofficial-builds.nodejs.org/download/release/v22.23.5/SHASUMS256.txt
///
/// Alpine has no official Node.js build, so both musl entries come from
/// unofficial-builds. When no musl build is pinned for the rootfs arch (for
/// example `armhf`), [NodeRuntimeService] reports `unsupported_alpine` instead
/// of installing a glibc build that a musl rootfs cannot exec.
///
/// TODO(node-version): bumping [NodeReleaseCatalog.version] means re-reading
/// both SHASUMS256.txt files above and replacing every checksum below.
library;

/// The C library a workspace rootfs is built against.
enum NodeLibc {
  glibc('glibc'),
  musl('musl');

  const NodeLibc(this.id);

  /// Stable identifier, also written into the on-disk install marker.
  final String id;
}

/// One downloadable Node.js tarball for a (libc, arch) pair.
class NodeRelease {
  const NodeRelease({
    required this.version,
    required this.libc,
    required this.arch,
    required this.url,
    required this.sha256,
    required this.archiveName,
    required this.rootDirectory,
  });

  /// Upstream Node.js version, e.g. `22.23.5`.
  final String version;

  /// C library this build links against.
  final NodeLibc libc;

  /// Node's own arch id: `arm64` or `x64`.
  final String arch;

  /// Absolute download URL of [archiveName].
  final String url;

  /// Lower-case hex sha256 of [archiveName], as published by the vendor.
  final String sha256;

  /// Tarball file name; its single top-level directory is [rootDirectory].
  final String archiveName;

  /// Directory the tarball unpacks into, e.g. `node-v22.23.5-linux-arm64`.
  final String rootDirectory;

  /// [url] as a [Uri] for the downloader.
  Uri get uri => Uri.parse(url);
}

/// Resolves the release to install for a rootfs distro/arch pair.
///
/// Returns null when the pair is not supported, which lets
/// [NodeRuntimeService] pick the precise failure code.
typedef NodeReleaseResolver = NodeRelease? Function(String distro, String arch);

/// The Node.js builds clab can install, and how to pick one for a workspace.
abstract final class NodeReleaseCatalog {
  /// The Node.js line clab pins. Keep [releases] and this value in sync.
  static const String version = '22.23.5';

  static const List<NodeRelease> releases = <NodeRelease>[
    NodeRelease(
      version: version,
      libc: NodeLibc.glibc,
      arch: 'arm64',
      archiveName: 'node-v22.23.5-linux-arm64.tar.gz',
      rootDirectory: 'node-v22.23.5-linux-arm64',
      url: 'https://nodejs.org/dist/v22.23.5/node-v22.23.5-linux-arm64.tar.gz',
      sha256: '8bd3dc69eee8f3f226315a80d7d1d4faccf217a4c8fae500168ac2e38f3bdba3',
    ),
    NodeRelease(
      version: version,
      libc: NodeLibc.glibc,
      arch: 'x64',
      archiveName: 'node-v22.23.5-linux-x64.tar.gz',
      rootDirectory: 'node-v22.23.5-linux-x64',
      url: 'https://nodejs.org/dist/v22.23.5/node-v22.23.5-linux-x64.tar.gz',
      sha256: 'c54118104acc524633b5abe106bbf44a53126ec8b4e5fa105cb92b5d7de8a1a1',
    ),
    NodeRelease(
      version: version,
      libc: NodeLibc.musl,
      arch: 'arm64',
      archiveName: 'node-v22.23.5-linux-arm64-musl.tar.gz',
      rootDirectory: 'node-v22.23.5-linux-arm64-musl',
      url: 'https://unofficial-builds.nodejs.org/download/release/v22.23.5/'
          'node-v22.23.5-linux-arm64-musl.tar.gz',
      sha256: '51c72e3a1385b10d4c862a40c845fc7bea5b19e30c7e109dbdcc2077c55e39bb',
    ),
    NodeRelease(
      version: version,
      libc: NodeLibc.musl,
      arch: 'x64',
      archiveName: 'node-v22.23.5-linux-x64-musl.tar.gz',
      rootDirectory: 'node-v22.23.5-linux-x64-musl',
      url: 'https://unofficial-builds.nodejs.org/download/release/v22.23.5/'
          'node-v22.23.5-linux-x64-musl.tar.gz',
      sha256: '5916fad10a05e47f2dcbd70f993a03967ffd51330f40415ec8afdd9928dc10be',
    ),
  ];

  /// The pinned release for [libc] + Node arch id, or null if there is none.
  static NodeRelease? find(NodeLibc libc, String arch) {
    for (final release in releases) {
      if (release.libc == libc && release.arch == arch) return release;
    }
    return null;
  }

  /// Maps the rootfs arch recorded in `.kelivo-version` (`arm64`/`amd64`/`armhf`)
  /// to Node's arch id, or null when Node publishes no build for it.
  static String? nodeArch(String rootfsArch) {
    switch (rootfsArch.trim().toLowerCase()) {
      case 'arm64':
        return 'arm64';
      case 'amd64' || 'x86_64':
        return 'x64';
      default:
        return null;
    }
  }

  /// glibc for the Debian family, musl for Alpine, null for a distro clab has
  /// no Node.js mapping for.
  static NodeLibc? libcFor(String distro) {
    switch (distro.trim().toLowerCase()) {
      case 'ubuntu' || 'debian':
        return NodeLibc.glibc;
      case 'alpine':
        return NodeLibc.musl;
      default:
        return null;
    }
  }

  /// Default [NodeReleaseResolver]: the release for a rootfs, or null when the
  /// distro/arch pair is unsupported.
  static NodeRelease? resolve(String distro, String arch) {
    final libc = libcFor(distro);
    final nodeArchId = nodeArch(arch);
    if (libc == null || nodeArchId == null) return null;
    return find(libc, nodeArchId);
  }
}
