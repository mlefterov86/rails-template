# Bootstrap image: everything needed to create a new Rails app with rails_template.rb,
# so the host needs only Docker (used by ./new-app).
#
# ruby (full Debian): build tools and client libraries for native gems (pg, mysql2, sqlite3),
# because `rails new` runs `bundle install`. Node.js + npm are copied from the official image
# (SPA apps run `npm install` during generation).
#
# Versions (decisions D-014, D-016): new projects start on the latest stable Ruby and Rails and the
# latest Node.js LTS. ./new-app builds with --pull and a daily REFRESH value, so the image is
# refreshed once a day. Pin a version only for a reason, e.g. `--build-arg RAILS_VERSION=8.1.4.1`.

ARG RUBY_VERSION=latest
ARG NODE_VERSION=lts

FROM node:${NODE_VERSION}-slim AS node

FROM ruby:${RUBY_VERSION}
# Empty = the latest Rails release
ARG RAILS_VERSION=
# Changes every day (set by ./new-app): re-runs the steps below, so a new Rails release is picked up
ARG REFRESH=

COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm && \
    ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

RUN echo "Bootstrap refresh: ${REFRESH:-none}" && \
    if [ -n "${RAILS_VERSION}" ]; then gem install rails -v "${RAILS_VERSION}" --no-document; \
    else gem install rails --no-document; fi && \
    gem install tty-prompt --no-document

# `rails new` makes the initial git commit: new-app passes the host's git name/email via
# GIT_AUTHOR_* / GIT_COMMITTER_*; these are only fallbacks.
RUN git config --system init.defaultBranch main && \
    git config --system user.name "rails-template" && \
    git config --system user.email "rails-template@localhost" && \
    git config --system --add safe.directory '*'

WORKDIR /apps
