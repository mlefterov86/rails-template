# Bootstrap image: everything needed to create a new Rails app with rails_template.rb,
# so the host needs only Docker (used by ./new-app).
#
# ruby (full Debian): build tools and client libraries for native gems (pg, mysql2, sqlite3),
# because `rails new` runs `bundle install`. Node.js + npm are copied from the official image
# (SPA apps run `npm install` during generation).

ARG RUBY_VERSION=4.0
ARG NODE_VERSION=lts

FROM node:${NODE_VERSION}-slim AS node

FROM ruby:${RUBY_VERSION}
ARG RAILS_VERSION=8.1.4.1

COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm && \
    ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

RUN gem install rails -v "${RAILS_VERSION}" --no-document && \
    gem install tty-prompt --no-document

# `rails new` makes the initial git commit: new-app passes the host's git name/email via
# GIT_AUTHOR_* / GIT_COMMITTER_*; these are only fallbacks.
RUN git config --system init.defaultBranch main && \
    git config --system user.name "rails-template" && \
    git config --system user.email "rails-template@localhost" && \
    git config --system --add safe.directory '*'

WORKDIR /apps
