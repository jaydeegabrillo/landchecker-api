# Page-based paging for list endpoints: ?page=2&per_page=20.
# Responses look like { "data": [...], "meta": { page, per_page, total, total_pages } }.
module Pagination
  DEFAULT_PER_PAGE = 20
  MAX_PER_PAGE = 100

  private
    def paginate(relation)
      page, per_page = page_params
      total = relation.count

      records = relation.offset((page - 1) * per_page).limit(per_page)
      meta = { page: page, per_page: per_page, total: total, total_pages: (total.to_f / per_page).ceil }
      [ records, meta ]
    end

    # [page, per_page] from the query string, checked.
    def page_params
      [
        whole_number_param(:page, default: 1, range: 1..),
        whole_number_param(:per_page, default: DEFAULT_PER_PAGE, range: 1..MAX_PER_PAGE)
      ]
    end

    # A whole number from the query string, or BadRequest naming the parameter.
    def whole_number_param(name, default: nil, range: nil)
      value = params[name]
      return default if value.blank?

      number = Integer(value.to_s, 10, exception: false)
      raise ErrorRendering::BadRequest, "Invalid parameter: #{name}" if number.nil? || (range && !range.cover?(number))

      number
    end
end
