class ApplicationController < ActionController::API
  include Authentication
  include ApiResponses
  include CircleAuthorization
  include Auditing
end
