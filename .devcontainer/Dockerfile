FROM debian:trixie-slim

ARG USERNAME=developer
ARG USER_UID=1000
ARG USER_GID=1000
ARG MISE_VERSION=2026.12.7

ENV DEBIAN_FRONTEND=noninteractive

# Install common system dependencies.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        build-essential \
        ca-certificates \
        curl \
        git \
        jq \
        openssh-client \
        pkg-config \
        ripgrep \
        unzip \
        xz-utils \
    && rm -rf /var/lib/apt/lists/*

# Create an unprivileged development user.
RUN groupadd --gid "${USER_GID}" "${USERNAME}" \
    && useradd \
        --uid "${USER_UID}" \
        --gid "${USER_GID}" \
        --create-home \
        --shell /bin/bash \
        "${USERNAME}"

# Establish the workspace.
RUN mkdir -p /workspace \
    && chown "${USERNAME}:${USERNAME}" /workspace

USER ${USERNAME}

ENV HOME=/home/${USERNAME}
ENV PATH="${HOME}/.local/bin:${HOME}/.local/share/mise/shims:${PATH}"

# Install the pinned mise release.
RUN curl -fsSL https://mise.run \
    | MISE_VERSION="${MISE_VERSION}" sh

WORKDIR /workspace

CMD ["sleep", "infinity"]
