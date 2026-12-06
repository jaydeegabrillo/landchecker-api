# Sample accounts. Log in with any of them using the password below.
password = "password123"

[
  { email: "jane@example.com", name: "Jane Doe" },   # a buyer with a watchlist
  { email: "john@example.com", name: "John Smith" }  # the agent who listed most samples
].each do |attributes|
  user = User.find_or_create_by!(email: attributes[:email]) do |new_user|
    new_user.name = attributes[:name]
    new_user.password = password
  end
  puts "User: #{user.email} (password: #{password})"
end
