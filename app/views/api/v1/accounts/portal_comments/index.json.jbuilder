json.payload do
  json.array! @comments, partial: 'api/v1/accounts/portal_comments/comment', as: :comment
end
json.meta do
  json.counts @counts
  json.total @total
  json.current_page @current_page
  json.per_page Api::V1::Accounts::PortalCommentsController::PER_PAGE
end
