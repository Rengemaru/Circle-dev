# TASK_00 スパイク専用。Rails 本体の Dockerfile ではない。
FROM ruby:3.4-slim

# 日本語フォント（検証用の仮フォント：IPAex明朝。Debian 公式パッケージ）
RUN apt-get update \
 && apt-get install -y --no-install-recommends fonts-ipaexfont-mincho build-essential \
 && apt-get clean

ENV BUNDLE_GEMFILE=/app/Backend/spike/Gemfile
WORKDIR /app/Backend/spike
COPY Gemfile ./
RUN bundle install
WORKDIR /app
