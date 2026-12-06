module JsonHelpers
  # The parsed body of the last response.
  def json_body
    JSON.parse(response.body)
  end
end
