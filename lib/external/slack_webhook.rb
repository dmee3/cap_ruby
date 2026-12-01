# frozen_string_literal: true

module External
  class SlackWebhook
    class Error < StandardError; end

    def self.post(url, payload)
      raise Error, 'Slack webhook URL is not set' if url.blank?

      response = Faraday.post(url, payload.to_json, 'Content-Type' => 'application/json')
      # Slack answers a bad payload with a 400 and a one-word reason in the body.
      raise Error, "Slack returned #{response.status}: #{response.body}" unless response.success?

      response
    end
  end
end
