FROM ruby:3.3-slim

# Install system packages needed for Rails and PostgreSQL client libraries
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential git libpq-dev libyaml-dev curl && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Install gems when Gemfile changes
COPY Gemfile Gemfile.lock* ./
RUN bundle install

# Bind Puma to 0.0.0.0 so requests reach the container
CMD ["bash", "-c", "rm -f tmp/pids/server.pid && bundle exec rails server -b 0.0.0.0 -p 3000"]