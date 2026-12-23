json.id comment.id
json.kind comment.kind
json.body comment.body
json.status comment.status
json.solution comment.solution
# Del foro al chat (docs/foro_a_chat_soporte_plan.md F2, D4): suena a problema de la cuenta de quien escribe.
json.account_problem PortalCommunity::SupportHint.problem?(comment.body)
json.votes_count comment.votes_count
json.author_name comment.author_name
json.author_email comment.user ? comment.user.email : comment.author_email
json.author_accounts comment.user ? comment.user.accounts.order(:id).limit(3).pluck(:name) : []
json.via comment.user_id ? 'session' : 'email'
json.created_at comment.created_at.to_i
json.moderated_at comment.moderated_at&.to_i
json.moderated_by comment.moderated_by&.name
json.article do
  json.id comment.article.id
  json.title comment.article.title
  json.slug comment.article.slug
  json.locale comment.article.category&.locale || comment.portal.default_locale
end
if comment.parent
  json.parent do
    json.id comment.parent.id
    json.author_name comment.parent.author_name
    json.body comment.parent.body.truncate(160)
  end
else
  json.parent nil
end
