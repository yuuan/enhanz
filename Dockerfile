FROM alpine:latest

# System packages
RUN apk add --no-cache \
    zsh \
    fzf \
    fd \
    eza \
    git \
    make \
    curl \
    util-linux-misc

# zoxide (musl binary from GitHub release)
RUN ARCH="$(uname -m)" && \
    VERSION="$(curl -fsSL https://api.github.com/repos/ajeetdsouza/zoxide/releases/latest | sed -n 's/.*"tag_name": *"v\([^"]*\)".*/\1/p')" && \
    curl -fsSL "https://github.com/ajeetdsouza/zoxide/releases/download/v${VERSION}/zoxide-${VERSION}-${ARCH}-unknown-linux-musl.tar.gz" \
    | tar xz -C /usr/local/bin zoxide

# ShellSpec
RUN git clone --depth 1 https://github.com/shellspec/shellspec.git /opt/shellspec && \
    cd /opt/shellspec && make install PREFIX=/usr/local

WORKDIR /app
COPY init.sh .shellspec ./
COPY spec/ spec/
COPY tools/ tools/

ENTRYPOINT ["shellspec"]
