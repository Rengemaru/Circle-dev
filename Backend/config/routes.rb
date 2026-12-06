Rails.application.routes.draw do
  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :api do
    namespace :v1 do
      # ログイン。POST /auth/login（開始）と GET /auth/callback の受け取りは OmniAuth が先に受ける。
      get "auth/login" => "auth#login"
      get "auth/callback" => "auth#callback"
      # 開発とテスト用のログイン口。本番とデモには経路そのものを置かない（config/initializers/auth.rb）
      if Rails.application.config.x.auth.dev_login_enabled?
        post "auth/dev_login" => "auth#dev_login"
        get "auth/dev_users" => "auth#dev_users" # 開発用のログイン口で選べる利用者の一覧
      end

      delete "session" => "sessions#destroy"

      # 保存期限の年数など、ログインした人なら誰でも読める設定（変えるのは /admin/settings）
      get "settings" => "settings#show"

      get "me" => "me#show"
      post "me" => "me#create"
      patch "me" => "me#update"
      get "departments/:code" => "departments#show"

      # 入部申請のためのサークル一覧（誰でも）
      get "circles" => "circles#index"

      # サークルの中のもの。「どのサークルの話か」を URL で決め、権限を1か所（CircleAuthorization）で確かめる
      scope "circles/:circle_id" do
        get "" => "circles#show"
        patch "" => "circles#update"
        get "home" => "homes#show"
        get "join_requests" => "join_requests#index"
        post "join_requests" => "join_requests#create"
        get "blocks" => "blocks#index"
        post "blocks" => "blocks#create"
        get "members" => "members#index"
        get "members/selectable" => "members#selectable"
        post "memberships/mark_submitted" => "memberships#mark_submitted"
        get "officers" => "officers#index"
        put "officers" => "officers#update"
        get "advisors" => "advisors#index"
        post "advisors" => "advisors#create"
        get "audit_logs" => "audit_logs#index"
        get "document_kinds" => "document_kinds#index"
        get "document_kinds/:kind" => "document_kinds#show"
        get "documents" => "documents#index"
        post "documents" => "documents#create"
        get "events" => "events#index"
      end

      # 1つのものへの操作。サークルはそのものから引く（ほかのサークルのものは 404）
      post "join_requests/:id/accept" => "join_requests#accept"
      post "join_requests/:id/reject" => "join_requests#reject"
      delete "join_requests/:id" => "join_requests#destroy"
      delete "blocks/:id" => "blocks#destroy"
      post "memberships/:id/withdraw" => "memberships#withdraw"
      patch "advisors/:id" => "advisors#update"
      delete "advisors/:id" => "advisors#destroy"

      # 書類。サークルは書類から引く。保存と確定は「版を足す」操作
      get "documents/:id" => "documents#show"
      delete "documents/:id" => "documents#destroy"
      put "documents/:id/autosave" => "documents#autosave"
      delete "documents/:id/autosave" => "documents#discard_autosave"
      post "documents/:id/unconfirm" => "documents#unconfirm"
      get "documents/:id/pdf" => "documents#pdf"
      get "documents/:id/versions" => "document_versions#index"
      post "documents/:id/versions" => "document_versions#create"
      get "documents/:id/versions/:number" => "document_versions#show"
      get "documents/:id/versions/:number/diff" => "document_versions#diff"
      post "documents/:id/versions/:number/revert" => "document_versions#revert"
      post "documents/:id/duplicate" => "documents#duplicate"

      # 全体の管理。全体の管理者（設定 SUPER_ADMIN_EMAILS の人）だけ。Admin::BaseController で確かめる
      namespace :admin do
        get "home" => "homes#show"
        get "circles" => "circles#index"
        post "circles" => "circles#create"
        patch "circles/:id" => "circles#update"
        put "circles/:id/officers" => "circles#officers"
        get "users" => "users#index"
        post "users/:id/suspend" => "users#suspend"
        post "users/:id/resume" => "users#resume"
        post "users/:id/phone_views" => "users#phone_view"
        get "audit_logs" => "audit_logs#index"
        get "audit_logs/actors" => "audit_logs#actors"
        get "settings" => "settings#show"
        patch "settings" => "settings#update"
      end
    end
  end
end
