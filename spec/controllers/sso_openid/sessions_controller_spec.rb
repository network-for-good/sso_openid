require 'rails_helper'

describe SsoOpenid::SessionsController, type: :controller do
  before do
    @routes = SsoOpenid::Engine.routes
  end

  describe "#new (NFG-3714)" do
    render_views

    it "renders the form as a standalone page" do
      get :new

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("<!DOCTYPE html>")
      expect(response.body).to include(%(id="sso-openid-request-form"))
      expect(response.body).to include(%(action="#{SsoOpenid::Paths.auth_path}"))
    end

    it "does not auto-submit the form when no Sec-Fetch-Site header is sent (requires a click)" do
      get :new

      expect(response.body).to include(%(type="submit"))
      expect(response.body).not_to match(/\.submit\(\)|requestSubmit/)
    end

    it "does not auto-submit a cross-site navigation" do
      request.headers["Sec-Fetch-Site"] = "cross-site"
      get :new

      expect(response.body).to include("Click the button to continue")
      expect(response.body).not_to match(/\.submit\(\)|requestSubmit/)
    end

    %w[same-origin same-site none SAME-SITE].each do |site|
      it "auto-submits when Sec-Fetch-Site is #{site}" do
        request.headers["Sec-Fetch-Site"] = site
        get :new

        expect(response.body).to include(%(document.getElementById("sso-openid-request-form").submit()))
        expect(response.body).to include(%(type="submit"))
      end
    end

    it "does not auto-submit an unknown Sec-Fetch-Site value" do
      request.headers["Sec-Fetch-Site"] = "bogus"
      get :new

      expect(response.body).not_to match(/\.submit\(\)|requestSubmit/)
    end

    it "varies the response on Sec-Fetch-Site" do
      get :new

      expect(response.headers["Vary"]).to include("Sec-Fetch-Site")
    end

    it "carries the query string over to the form action" do
      get :new, params: { login_hint: "user@example.com" }

      expect(response.body).to include(%(action="#{SsoOpenid::Paths.auth_path}?login_hint=user%40example.com"))
    end
  end

  describe "#create" do
    let(:omniauth_data) { double('omniauth_data') }
    let(:admin) { double('Admin', uid: 'abc-123', id: 1) }
    let(:subdomain) { 'test' }
    let(:ip) { '127.0.0.1' }

    before do
      allow(request).to receive(:subdomain).and_return(subdomain)
      allow(request).to receive(:ip).and_return(ip)
      allow(request).to receive(:env).and_return({ 'omniauth.auth' => omniauth_data })
      allow(Admin).to receive(:from_omniauth).and_return(admin)
    end

    context "when admin is nil" do
      let(:admin) { nil }

      it "calls failure" do
        expect(controller).to receive(:failure)
        post :create
      end
    end

    context "when admin has restricted access" do
      before do
        allow(admin).to receive(:respond_to?).with(:restrict_access?).and_return(true)
        allow(admin).to receive(:restrict_access?).and_return(true)
        allow(controller).to receive(:sso_openid_failure_path).and_return('/failure')
      end

      it "sets an error flash message" do
        post :create
        expect(flash[:error]).to eq("You don't have permission to access this site.")
      end

      it "redirects to failure path" do
        post :create
        expect(response).to redirect_to('/failure')
      end
    end

    context "when admin is inactive" do
      before do
        allow(admin).to receive(:respond_to?).with(:restrict_access?).and_return(false)
        allow(admin).to receive(:respond_to?).with(:status).and_return(true)
        allow(admin).to receive(:status).and_return('inactive')
        allow(controller).to receive(:sso_openid_failure_path).and_return('/failure')
      end

      it "sets an error flash message" do
        post :create
        expect(flash[:error]).to eq("You cannot access this site. Your account has been disabled.")
      end

      it "redirects to failure path" do
        post :create
        expect(response).to redirect_to('/failure')
      end
    end

    context "when admin is valid" do
      let(:after_sign_in_path) { '/' }

      before do
        allow(admin).to receive(:respond_to?).with(:restrict_access?).and_return(false)
        allow(admin).to receive(:respond_to?).with(:status).and_return(true)
        allow(admin).to receive(:status).and_return('active')
        allow(controller).to receive(:sso_openid_sign_in)
        allow(controller).to receive(:sso_openid_after_sign_in_path).and_return(after_sign_in_path)
      end

      it "signs in the admin" do
        expect(controller).to receive(:sso_openid_sign_in).with(admin)
        # Stub redirect_to to avoid Rails 7.2 UnsafeRedirectError in tests
        allow(controller).to receive(:redirect_to)
        post :create
      end

      it "sets a success flash message" do
        # Stub redirect_to to avoid Rails 7.2 UnsafeRedirectError in tests
        allow(controller).to receive(:redirect_to)
        post :create
        expect(flash[:notice]).to eq("You have logged in successfully.")
      end

      it "redirects to after sign in path" do
        expect(controller).to receive(:redirect_to).with(after_sign_in_path)
        post :create
      end
    end
  end

  describe "max_auth_age (NFG-4485)" do
    let(:max_auth_age) { 12.hours }

    around do |example|
      SsoOpenid.configure { |c| c.max_auth_age = max_auth_age }
      example.run
    ensure
      SsoOpenid.configure { |c| c.max_auth_age = nil }
    end

    describe "#setup" do
      let(:strategy) { double('strategy', options: { client_options: {} }) }

      before do
        allow(request).to receive(:env).and_return({ 'omniauth.strategy' => strategy })
        allow(controller).to receive(:sso_openid).and_return(double(callback_url: 'https://app.test/callback'))
      end

      it "sends max_age as an extra authorize param, in seconds" do
        get :setup
        expect(strategy.options[:extra_authorize_params][:max_age]).to eq(43_200)
      end

      context "when max_auth_age is not configured" do
        let(:max_auth_age) { nil }

        it "does not send max_age" do
          get :setup
          expect(strategy.options[:extra_authorize_params].to_h).not_to have_key(:max_age)
        end
      end
    end

    describe "#create" do
      let(:admin) { double('Admin', uid: 'abc-123', id: 1) }
      let(:auth_time) { Time.now.to_i - 60 }
      let(:omniauth_data) do
        OmniAuth::AuthHash.new(credentials: { id_token: JSON::JWT.new(auth_time: auth_time).to_s })
      end

      before do
        allow(request).to receive(:subdomain).and_return('test')
        allow(request).to receive(:ip).and_return('127.0.0.1')
        allow(request).to receive(:env).and_return({ 'omniauth.auth' => omniauth_data })
        allow(Admin).to receive(:from_omniauth).and_return(admin)
        allow(controller).to receive(:sso_openid).and_return(double(auth_url: 'https://app.test/auth'))
        allow(controller).to receive(:sso_openid_after_sign_in_path).and_return('/home')
        allow(controller).to receive(:sso_openid_sign_in)
      end

      it "signs in when the login is fresh" do
        expect(controller).to receive(:sso_openid_sign_in).with(admin)
        expect(controller).to receive(:redirect_to).with('/home')
        post :create
      end

      context "when auth_time is older than max_auth_age" do
        let(:auth_time) { Time.now.to_i - 19.hours.to_i }

        it "does not sign in, and sends the user to Auth0 logout then the login screen" do
          expect(controller).not_to receive(:sso_openid_sign_in)
          expect(Admin).not_to receive(:from_omniauth)
          post :create
          expect(response.location).to include('/v2/logout')
          expect(response.location).to include(CGI.escape('https://app.test/auth'))
        end
      end

      context "when the id_token has no auth_time" do
        let(:omniauth_data) { OmniAuth::AuthHash.new(credentials: { id_token: JSON::JWT.new(sub: 'x').to_s }) }

        it "does not sign in" do
          expect(controller).not_to receive(:sso_openid_sign_in)
          post :create
          expect(response).to have_http_status(:redirect)
        end
      end

      context "when max_auth_age is not configured" do
        let(:max_auth_age) { nil }
        let(:auth_time) { Time.now.to_i - 70.hours.to_i }

        it "does not check auth_time" do
          expect(controller).to receive(:sso_openid_sign_in).with(admin)
          allow(controller).to receive(:redirect_to)
          post :create
        end
      end
    end
  end

  describe "#destroy" do
    before do
      session[:admin_uid] = 'abc-123'
      session[:admin_id] = 1
    end

    subject { get :destroy }

    it "removes the session uid" do
      subject
      expect(session[:admin_uid]).to be_nil
    end

    it "removes the session id" do
      subject
      expect(session[:admin_id]).to be_nil
    end

    it "redirects the user to whatever is returned from the sso_openid_after_sign_out_path method" do
      # the sso_openid_after_sign_out_path method must be defined in the application
      # controller of the containing application
      application_redirect_path = "https://unknown-host.example.com/my/applications/redirect/path"
      allow(controller).to receive(:sso_openid_after_sign_out_path).and_return(application_redirect_path)
      subject
      expect(response).to redirect_to(application_redirect_path)
    end
  end

  describe "#sso_openid_after_sign_out_path" do
    context "when host app defines the method" do
      it "calls super and uses host app's implementation" do
        allow(controller).to receive(:host_app_defines_method?).with(:sso_openid_after_sign_out_path).and_return(true)
        # The dummy app defines this method to return root_path
        expect(controller.send(:sso_openid_after_sign_out_path)).to eq(Dummy::Application.routes.url_helpers.root_path)
      end
    end

    context "when host app doesn't define the method" do
      let(:configuration) { SsoOpenid::Configuration.new }

      before do
        configuration.discovery_endpoint = 'https://auth.example.com'
        configuration.identifier = 'client-id-123'
        SsoOpenid.configuration = configuration
        allow(controller).to receive(:host_app_defines_method?).with(:sso_openid_after_sign_out_path).and_return(false)
        allow(controller).to receive(:sso_openid).and_return(double(auth_url: 'https://example.com/auth'))
        allow(controller).to receive(:request).and_return(double(host: 'example.com', port: 443, subdomain: 'www'))
      end

      it "returns the auth0 logout URL" do
        path = controller.send(:sso_openid_after_sign_out_path)
        expect(path).to include('https://auth.example.com/v2/logout')
        expect(path).to include('client_id=client-id-123')
        expect(path).to include('returnTo=')
      end
    end
  end

  describe "#sso_openid_failure_path" do
    context "when host app defines the method" do
      it "calls super and uses host app's implementation" do
        allow(controller).to receive(:host_app_defines_method?).with(:sso_openid_failure_path).and_return(true)
        # The dummy app defines this method to return root_path
        expect(controller.send(:sso_openid_failure_path)).to eq(Dummy::Application.routes.url_helpers.root_path)
      end
    end

    context "when host app doesn't define the method" do
      let(:configuration) { SsoOpenid::Configuration.new }

      before do
        configuration.discovery_endpoint = 'https://auth.example.com'
        configuration.identifier = 'client-id-123'
        SsoOpenid.configuration = configuration
        allow(controller).to receive(:host_app_defines_method?).with(:sso_openid_failure_path).and_return(false)
        allow(controller).to receive(:sso_openid).and_return(double(auth_url: 'https://example.com/auth'))
        allow(controller).to receive(:request).and_return(double(host: 'example.com', port: 443, subdomain: 'www'))
      end

      it "returns the auth0 logout URL" do
        path = controller.send(:sso_openid_failure_path)
        expect(path).to include('https://auth.example.com/v2/logout')
        expect(path).to include('client_id=client-id-123')
        expect(path).to include('returnTo=')
      end
    end
  end

  describe "#setup" do
    let(:omniauth_strategy) { double('omniauth_strategy', options: { client_options: {}, login_hint: nil, acr_values: nil }) }

    before do
      allow(controller).to receive(:omniauth_strategy).and_return(omniauth_strategy)
      allow(controller).to receive(:sso_openid).and_return(double(callback_url: 'https://example.com/callback'))
      allow(request).to receive(:subdomain).and_return('www')
      allow(request).to receive(:host).and_return('example.com')
      allow(request).to receive(:port).and_return(443)
      allow(Rails.logger).to receive(:info)
      # Reset configuration before each test
      SsoOpenid.configuration = nil
    end

    it "sets the redirect_uri in omniauth strategy options" do
      get :setup
      expect(omniauth_strategy.options[:client_options][:redirect_uri]).to eq('https://example.com/callback')
    end

    it "logs the redirect_uri" do
      expect(Rails.logger).to receive(:info).with("sso_openid: setting redirect_uri to https://example.com/callback")
      get :setup
    end

    it "returns status 200" do
      get :setup
      expect(response.status).to eq(200)
    end

    context "with login_hint parameter" do
      it "sets login_hint in omniauth strategy options" do
        get :setup, params: { login_hint: 'user@example.com' }
        expect(omniauth_strategy.options[:login_hint]).to eq('user@example.com')
      end
    end

    context "with activated parameter" do
      it "sets acr_values for activated in omniauth strategy options" do
        get :setup, params: { activated: 'true' }
        expect(omniauth_strategy.options[:acr_values]).to eq('activated:true')
      end
    end

    context "with pwdReset parameter" do
      it "sets acr_values for pwdReset in omniauth strategy options" do
        get :setup, params: { pwdReset: 'true' }
        expect(omniauth_strategy.options[:acr_values]).to eq('pwdReset:true')
      end
    end

    context "with connection_name configured" do
      let(:configuration) { SsoOpenid::Configuration.new }

      before do
        configuration.connection_name = 'Username-Password-Authentication'
        SsoOpenid.configuration = configuration
      end

      it "sets connection in extra_authorize_params when connection_name is configured" do
        get :setup
        expect(omniauth_strategy.options[:extra_authorize_params][:connection]).to eq('Username-Password-Authentication')
      end

      it "initializes extra_authorize_params hash if it doesn't exist" do
        omniauth_strategy.options.delete(:extra_authorize_params)
        get :setup
        expect(omniauth_strategy.options[:extra_authorize_params]).to be_a(Hash)
        expect(omniauth_strategy.options[:extra_authorize_params][:connection]).to eq('Username-Password-Authentication')
      end

      it "works with custom database connection names" do
        configuration.connection_name = 'production-users-db'
        get :setup
        expect(omniauth_strategy.options[:extra_authorize_params][:connection]).to eq('production-users-db')
      end
    end

    context "without connection_name configured" do
      before do
        SsoOpenid.configuration = nil
      end

      it "does not set connection in extra_authorize_params when connection_name is not configured" do
        get :setup
        expect(omniauth_strategy.options.key?(:extra_authorize_params)).to be_falsey
      end
    end

    context "with connection_name set to empty string" do
      let(:configuration) { SsoOpenid::Configuration.new }

      before do
        configuration.connection_name = ''
        SsoOpenid.configuration = configuration
      end

      it "does not set connection in extra_authorize_params when connection_name is empty" do
        get :setup
        expect(omniauth_strategy.options.key?(:extra_authorize_params)).to be_falsey
      end
    end
  end

  describe "private methods" do
    let(:admin) { double('Admin') }

    describe "#admin_access_restricted?" do
      it "returns true when admin responds to restrict_access? and it returns true" do
        allow(admin).to receive(:respond_to?).with(:restrict_access?).and_return(true)
        allow(admin).to receive(:restrict_access?).and_return(true)
        expect(controller.send(:admin_access_restricted?, admin)).to be true
      end

      it "returns false when admin doesn't respond to restrict_access?" do
        allow(admin).to receive(:respond_to?).with(:restrict_access?).and_return(false)
        expect(controller.send(:admin_access_restricted?, admin)).to be false
      end

      it "returns false when admin responds to restrict_access? but it returns false" do
        allow(admin).to receive(:respond_to?).with(:restrict_access?).and_return(true)
        allow(admin).to receive(:restrict_access?).and_return(false)
        expect(controller.send(:admin_access_restricted?, admin)).to be false
      end
    end

    describe "#admin_inactive?" do
      it "returns true when admin responds to status and status is not 'active'" do
        allow(admin).to receive(:respond_to?).with(:status).and_return(true)
        allow(admin).to receive(:status).and_return('inactive')
        expect(controller.send(:admin_inactive?, admin)).to be true
      end

      it "returns false when admin doesn't respond to status" do
        allow(admin).to receive(:respond_to?).with(:status).and_return(false)
        expect(controller.send(:admin_inactive?, admin)).to be false
      end

      it "returns false when admin status is 'active'" do
        allow(admin).to receive(:respond_to?).with(:status).and_return(true)
        allow(admin).to receive(:status).and_return('active')
        expect(controller.send(:admin_inactive?, admin)).to be false
      end
    end

    describe "#host_app_defines_method?" do
      it "returns true when ApplicationController defines the method" do
        expect(controller.send(:host_app_defines_method?, :sso_openid_after_sign_out_path)).to be true
      end

      it "returns false when ApplicationController doesn't define the method" do
        expect(controller.send(:host_app_defines_method?, :nonexistent_method)).to be false
      end
    end

    describe "#request_params" do
      before do
        allow(request).to receive(:host).and_return('example.com')
        allow(request).to receive(:port).and_return(443)
        allow(request).to receive(:subdomain).and_return('www')
      end

      it "returns a hash with host, port, and subdomain" do
        expect(controller.send(:request_params)).to eq({
          host: 'example.com',
          port: 443,
          subdomain: 'www'
        })
      end
    end
  end
end
