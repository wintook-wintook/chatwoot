json.partial! 'api/v1/accounts/portal_comments/comment', comment: @comment
json.pending_count @portal.portal_comments.pending.count
