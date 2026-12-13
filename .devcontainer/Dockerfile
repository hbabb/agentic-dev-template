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
RUN groupadd --non-unique --gid "${USER_GID}" "${USERNAME}" \
    && useradd \
        --uid "${USER_UID}" \
        --gid "${USER_GID}" \
        --create-home \
        --shell /bin/bash \
        "${USERNAME}"

# Docker copies directory ownership into new, empty authentication volumes.
RUN install -d -o "$USERNAME" -g "$USERNAME" /workspace /claude-state \
    /home/$USERNAME/.codex /home/$USERNAME/.coderabbit

USER ${USERNAME}
ENV HOME=/home/${USERNAME}
ENV PATH="${HOME}/.local/bin:${HOME}/.local/share/mise/shims:${PATH}"

RUN curl -fsSL https://mise.run -o /tmp/mise-install \
    && MISE_VERSION="${MISE_VERSION}" sh /tmp/mise-install \
    && rm /tmp/mise-install

# Node runs the tooling only. Applications select their own runtimes.
RUN mise use --global node@26.14 just@1.59.0 uv@0.13.15 npm:sfw@2.0.6 \
    && mise exec -- sfw npm install --global --prefix "$HOME/.local" \
        @openai/codex@0.177.4 @anthropic-ai/claude-code@2.1.346 \
    && mise reshim

RUN curl -fsSL https://cli.coderabbit.ai/install.sh -o /tmp/cr-install \
    && CODERABBIT_VERSION=0.9.9 sh /tmp/cr-install </dev/null \
    && rm /tmp/cr-install \
    && coderabbit --version

WORKDIR /workspace
ENV MISE_TRUSTED_CONFIG_PATHS=/workspace
ENV MISE_OVERRIDE_CONFIG_FILENAMES=mise.toml GIT_NO_REPLACE_OBJECTS=1
COPY --chown=${USER_UID}:${USER_GID} mise.toml ./
RUN mise install
# Login shells reset PATH on Debian. Keep mise tools available to Codex.
RUN echo 'export PATH="$HOME/.local/share/mise/shims:$PATH"' >> "$HOME/.profile"
CMD ["sleep", "infinity"]
