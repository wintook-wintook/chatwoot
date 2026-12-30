require 'rails_helper'

# GO0 (docs/dali_terceros_y_correo_plan.md §6)
RSpec.describe GoogleErrorReason do
  it 'dice de quién es cada error de Google' do
    { 'Token refresh failed: {"error": "invalid_grant"}' => :reconnect, 'Google Calendar API error 401: x' => :reconnect,
      'Token refresh failed: {"error": "invalid_client"}' => :ours, 'Token refresh failed: <html>' => :down,
      'Sheets API error 403: Google Sheets API has not been used in project 1' => :ours,
      'Sheets API error 403: ACCESS_TOKEN_SCOPE_INSUFFICIENT' => :scopes, 'Sheets API error 429: RESOURCE_EXHAUSTED' => :limit,
      'Google Calendar API error 403: {"reason": "rateLimitExceeded"}' => :limit, 'Drive export error 503: x' => :down,
      'Net::ReadTimeout: execution expired' => :down, 'Drive export error 404: File not found' => :no_access,
      'Sheets API error 403: The caller does not have permission PERMISSION_DENIED' => :no_access,
      'Sheets API error 400: This operation is not supported for this document' => :wrong_type,
      'Sheets API error 400: Unable to parse range: Hoja9!A1' => :range, 'algo raro' => nil }.each do |error, kind|
      expect(described_class.kind(error)).to eq(kind), error
    end
  end
end
