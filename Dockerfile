# syntax=docker/dockerfile:1
# Stages: base -> dev (development, tests and lint; the repo is bind-mounted)
#         base -> build -> production (the released image)

ARG RUBY_VERSION=4.0.10
FROM ruby:${RUBY_VERSION}-slim-trixie AS base

WORKDIR /rails

# Runtime libraries only: libpq for pg, libyaml for psych, curl for health checks.
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y curl libpq5 libyaml-0-2 && \
    rm -rf /var/lib/apt/lists/*

ENV BUNDLE_PATH=/usr/local/bundle \
    LANG=C.UTF-8

# ---------------------------------------------------------------------------
FROM base AS dev

RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential git libpq-dev libyaml-dev pkg-config shellcheck && \
    rm -rf /var/lib/apt/lists/*

ENV RAILS_ENV=development

COPY Gemfile Gemfile.lock .ruby-version ./
RUN --mount=type=cache,target=/root/.cache bundle install

CMD ["bin/rails", "server", "-b", "0.0.0.0"]

# ---------------------------------------------------------------------------
FROM base AS build

RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential git libpq-dev libyaml-dev pkg-config && \
    rm -rf /var/lib/apt/lists/*

ENV RAILS_ENV=production \
    BUNDLE_DEPLOYMENT=1 \
    BUNDLE_WITHOUT=development:test

COPY Gemfile Gemfile.lock .ruby-version ./
RUN bundle install && \
    rm -rf ~/.bundle/ "${BUNDLE_PATH}"/ruby/*/cache "${BUNDLE_PATH}"/ruby/*/bundler/gems/*/.git && \
    bundle exec bootsnap precompile --gemfile

COPY . .

RUN bundle exec bootsnap precompile app/ lib/ && \
    SECRET_KEY_BASE_DUMMY=1 ./bin/rails assets:precompile

# ---------------------------------------------------------------------------
FROM base AS production

ARG APP_VERSION=dev
ENV RAILS_ENV=production \
    BUNDLE_DEPLOYMENT=1 \
    BUNDLE_WITHOUT=development:test \
    APP_VERSION=${APP_VERSION}

LABEL org.opencontainers.image.source="https://github.com/pdxhackerspace/macvlan-registry" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.version="${APP_VERSION}"

COPY --from=build "${BUNDLE_PATH}" "${BUNDLE_PATH}"
COPY --from=build /rails /rails

RUN groupadd --system --gid 1000 rails && \
    useradd rails --uid 1000 --gid 1000 --create-home --shell /bin/bash && \
    mkdir -p log tmp && chown -R rails:rails log tmp
USER 1000:1000

EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s CMD ["curl", "-fsS", "http://localhost:3000/up"]

ENTRYPOINT ["/rails/bin/docker-entrypoint"]
CMD ["bin/rails", "server", "-b", "0.0.0.0", "-p", "3000"]
