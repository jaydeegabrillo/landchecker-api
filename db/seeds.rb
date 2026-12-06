# Sample data for local development. Load it with scripts/seed.ps1 (Windows) or
# scripts/seed.sh (Mac/Linux), or: docker compose run --rm web bin/rails db:seed
#
# Safe to run again: existing records are left alone, nothing is duplicated.
# Does nothing outside development, so sample data never reaches production.
return unless Rails.env.development?

# Order matters: listings need their owners, the watchlist needs listings.
# bulk_properties adds thousands of generated listings (see that file for how many).
%w[ users properties bulk_properties watchlist ].each do |name|
  load Rails.root.join("db/seeds/#{name}.rb")
end
