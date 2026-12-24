apt-get update
apt-get install -y --no-install-recommends build-essential unzip

# Bazelisk selects the version specified by the checkout's .bazelversion.
curl --fail --silent --show-error --location \
  --output /usr/local/bin/bazel \
  https://github.com/bazelbuild/bazelisk/releases/download/v1.27.0/bazelisk-linux-amd64
printf '%s  %s\n' e1508323f347ad1465a887bc5d2bfb91cffc232d11e8e997b623227c6b32fb76 \
  /usr/local/bin/bazel | sha256sum --check
chmod 0755 /usr/local/bin/bazel

# Hosted Linux steps start as root. Keep the build and tests unprivileged.
useradd --create-home --shell /bin/bash buildbarn
git config --global --add safe.directory "$PWD"
chown -R buildbarn:buildbarn "$PWD"

bazel() {
  runuser --user buildbarn -- /usr/local/bin/bazel "$@"
}
