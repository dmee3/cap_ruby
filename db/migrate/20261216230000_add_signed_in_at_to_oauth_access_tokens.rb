# frozen_string_literal: true

class AddSignedInAtToOauthAccessTokens < ActiveRecord::Migration[7.2]
  def change
    # Null on the token issued at sign-in itself, where created_at says the same.
    add_column :oauth_access_tokens, :signed_in_at, :datetime
  end
end
