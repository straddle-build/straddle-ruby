# frozen_string_literal: true

module Straddle
  module Internal
    module Transport
      # @api private
      #
      # @abstract
      class BaseClient
        extend Straddle::Internal::Util::SorbetRuntimeSupport

        # from whatwg fetch spec
        MAX_REDIRECTS = 20

        # Longest wait, in seconds, a `retry-after-ms` or `Retry-After` header may ask for before the
        # client's own backoff is used instead.
        MAX_RETRY_AFTER = 60

        # rubocop:disable-next Style/MutableConstant
        PLATFORM_HEADERS = {
          "x-scalar-arch" => Straddle::Internal::Util.arch,
          "x-scalar-lang" => "ruby",
          "x-scalar-os" => Straddle::Internal::Util.os,
          "x-scalar-package-version" => Straddle::VERSION,
          "x-scalar-runtime" => ::RUBY_ENGINE,
          "x-scalar-runtime-version" => ::RUBY_ENGINE_VERSION
        }

        class << self
          # @api private
          #
          # @param req [Hash{Symbol=>Object}]
          #
          # @raise [ArgumentError]
          def validate!(req)
            keys = %i[method path query headers body unwrap page stream model security options]
            case req
            in Hash
              req.each_key do |k|
                unless keys.include?(k)
                  raise ArgumentError.new("Request `req` keys must be one of #{keys}, got #{k.inspect}")
                end
              end
            else
              raise ArgumentError.new("Request `req` must be a Hash or RequestOptions, got #{req.inspect}")
            end
          end

          # @api private
          #
          # @param status [Integer]
          # @param headers [Hash{String=>String}]
          #
          # @return [Boolean]
          def should_retry?(status, headers:)
            coerced = Straddle::Internal::Util.coerce_boolean(headers["x-should-retry"])
            case [coerced, status]
            in [true | false, _]
              coerced
            in [_, 408 | 409 | 429 | 500..]
              # retry on:
              # 408: timeouts
              # 409: locks
              # 429: rate limits
              # 500+: unknown errors
              true
            else
              false
            end
          end

          # @api private
          #
          # The wait in seconds a `retry-after-ms` or `Retry-After` header asks for, when it is a
          # finite value over zero and at most {MAX_RETRY_AFTER}; otherwise `nil`, and the caller backs
          # off on its own schedule.
          #
          # Both headers come from the server, so neither is trusted: a negative or past value would
          # make `sleep` raise, and an hour or `1e400` would park the call. `Retry-After` is seconds
          # or an HTTP date; a date that does not parse is ignored rather than raised.
          #
          # @param headers [Hash{String=>String}, Net::HTTPResponse]
          #
          # @return [Float, nil]
          def retry_after(headers)
            millis = Float(headers["retry-after-ms"], exception: false)
            if millis&.finite? && millis.positive? && millis <= self::MAX_RETRY_AFTER * 1000
              return millis / 1000
            end

            header = headers["retry-after"]
            return nil if header.nil?

            seconds = Float(header, exception: false)
            seconds ||=
              begin
                Time.httpdate(header.to_s) - Time.now
              rescue ArgumentError, RangeError
                nil
              end
            seconds.to_f if seconds&.finite? && seconds.positive? && seconds <= self::MAX_RETRY_AFTER
          end

          # @api private
          #
          # Whether a response is a redirect the client follows: a 301, 302, 303, 307 or 308 that
          # names a `location`, the statuses the fetch spec follows. A 300 only offers choices, a 304
          # tells a conditional request its copy is current, and a redirect with no `location` names
          # no target, so `send_request` treats each as the server's answer and raises it as a status
          # error, as it does a 4xx.
          #
          # @param status [Integer]
          # @param headers [Hash{String=>String}]
          #
          # @return [Boolean]
          def redirect?(status, headers:)
            case status
            in 301 | 302 | 303 | 307 | 308
              # Net::HTTP strips a blank `location` to "", which `URI.join` resolves to the request's
              # own URL, so it would be re-requested until the redirect limit.
              !headers["location"].to_s.strip.empty?
            else
              false
            end
          end

          # @api private
          #
          # @param request [Hash{Symbol=>Object}] .
          #
          #   @option request [Symbol] :method
          #
          #   @option request [URI::Generic] :url
          #
          #   @option request [Hash{String=>String}] :headers
          #
          #   @option request [Object] :body
          #
          #   @option request [Integer] :max_retries
          #
          #   @option request [Float] :timeout
          #
          # @param status [Integer]
          #
          # @param response_headers [Hash{String=>String}]
          #
          # @param base_url [URI::Generic] the client's base URL, whose origin is the only one its
          #   credentials belong to
          #
          # @param credential_headers [Array<String>] lowercase names of the client's header
          #   credentials, its `auth_header_keys`
          #
          # @return [Hash{Symbol=>Object}]
          def follow_redirect(request, status:, response_headers:, base_url:, credential_headers:)
            method, url, headers = request.fetch_values(:method, :url, :headers)
            # `send_request` only passes a response `redirect?` accepted. The rescue covers a call
            # handed a 3xx with no `location` (`ArgumentError`), and a `location` that is not a valid
            # URI reference (`URI::Error`), such as one with a space or a bad `%` escape, or two
            # `Location` headers Net::HTTP joined into "/a, /b".
            location =
              Kernel.then do
                URI.join(url, response_headers["location"])
              rescue ArgumentError, URI::Error
                message = "Server responded with status #{status} but no valid location header."
                raise Straddle::Errors::APIConnectionError.new(
                  url: url,
                  response: response_headers,
                  message: message
                )
              end

            request = {**request, url: location}

            case [url.scheme, location.scheme]
            in ["https", "http"]
              message = "Tried to redirect to a insecure URL"
              raise Straddle::Errors::APIConnectionError.new(
                url: url,
                response: response_headers,
                message: message
              )
            else
              nil
            end

            # from whatwg fetch spec
            case [status, method]
            in [301 | 302, :post] | [303, _]
              drop = %w[content-encoding content-language content-length content-location content-type]
              request = {
                **request,
                method: method == :head ? :head : :get,
                headers: headers.except(*drop),
                body: nil
              }
            else
            end

            # from undici
            if Straddle::Internal::Util.uri_origin(url) !=
               Straddle::Internal::Util.uri_origin(location)
              drop = %w[authorization cookie host proxy-authorization]
              request = {**request, headers: request.fetch(:headers).except(*drop)}
            end

            # The list above only knows the standard credential headers, so an API key sent in a
            # header of its own (`x-api-key`) would otherwise follow any redirect to a foreign host,
            # and a 307/308 would carry the method and body with it. The drop is sticky: nothing
            # re-adds a header once it is gone, so a chain that returns to the client's origin after
            # a foreign hop still arrives without it.
            if Straddle::Internal::Util.uri_origin(base_url) !=
               Straddle::Internal::Util.uri_origin(location)
              request = {**request, headers: request.fetch(:headers).except(*credential_headers)}
            end

            request
          end

          # @api private
          #
          # @param status [Integer, Straddle::Errors::APIConnectionError]
          # @param stream [Enumerable<String>, nil]
          def reap_connection!(status, stream:)
            case status
            in ..199 | 300..499
              stream&.each { next }
            in Straddle::Errors::APIConnectionError | 500.. then
              Straddle::Internal::Util.close_fused!(stream)
            else
            end
          end
        end

        # @return [URI::Generic]
        attr_reader :base_url

        # @return [Float]
        attr_reader :timeout

        # @return [Integer]
        attr_reader :max_retries

        # @return [Float]
        attr_reader :initial_retry_delay

        # @return [Float]
        attr_reader :max_retry_delay

        # @return [Hash{String=>String}]
        attr_reader :headers

        # @return [String, nil]
        attr_reader :idempotency_header

        # @api private
        # @return [Straddle::Internal::Transport::PooledNetRequester]
        attr_reader :requester

        # @api private
        #
        # @param base_url [String]
        # @param timeout [Float]
        # @param max_retries [Integer]
        # @param initial_retry_delay [Float]
        # @param max_retry_delay [Float]
        # @param headers [Hash{String=>String, Integer, Array<String, Integer, nil>, nil}]
        # @param idempotency_header [String, nil]
        def initialize(
          base_url:,
          timeout: 0.0,
          max_retries: 0,
          initial_retry_delay: 0.0,
          max_retry_delay: 0.0,
          headers: {},
          idempotency_header: nil
        )
          @requester = Straddle::Internal::Transport::PooledNetRequester.new
          @headers =
            Straddle::Internal::Util.normalized_headers(
              self.class::PLATFORM_HEADERS,
              {
                "accept" => "application/json",
                "content-type" => "application/json",
                "user-agent" => user_agent
              },
              headers
            )
          @base_url_components = Straddle::Internal::Util.parse_uri(base_url)
          @base_url = Straddle::Internal::Util.unparse_uri(@base_url_components)
          @idempotency_header = idempotency_header&.to_s&.downcase
          @timeout = timeout
          @max_retries = max_retries
          @initial_retry_delay = initial_retry_delay
          @max_retry_delay = max_retry_delay
        end

        # @api private
        #
        # @return [Hash{String=>String}]
        private def auth_headers = {}

        # @api private
        #
        # The credential headers one request is sent with, given the security requirement groups its
        # operation passes as `security:` (`nil` for the client's default). A client that scopes its
        # credentials per operation overrides this; every other one sends all of `auth_headers`.
        #
        # @param _security [Array<Array<String>>, nil]
        #
        # @return [Hash{String=>String}]
        private def auth_headers_for(_security) = auth_headers

        # @api private
        #
        # Lowercased names of every header credential `auth_headers` can write, whether or not the
        # client holds a value for it. A redirect that leaves the base URL's origin drops these, so a
        # key passed per call through `extra_headers` is dropped the same as one the client holds.
        #
        # @return [Array<String>]
        private def auth_header_keys = []

        # @api private
        #
        # A literal rather than `self.class.name`: a class name is namespaced (`Acme::Client`), and
        # `:` is not a token character (RFC 9110 §5.6.2).
        #
        # @return [String]
        private def user_agent = "Straddle/Ruby #{Straddle::VERSION}"

        # @api private
        #
        # @return [String]
        private def generate_idempotency_key = "scalar-ruby-retry-#{SecureRandom.uuid}"

        # @api private
        #
        # @param req [Hash{Symbol=>Object}] .
        #
        #   @option req [Symbol] :method
        #
        #   @option req [String, Array<String>] :path
        #
        #   @option req [Hash{String=>Array<String>, String, nil}, nil] :query
        #
        #   @option req [Hash{String=>String, Integer, Array<String, Integer, nil>, nil}, nil] :headers
        #
        #   @option req [Object, nil] :body
        #
        #   @option req [Symbol, Integer, Array<Symbol, Integer>, Proc, nil] :unwrap
        #
        #   @option req [Class<Straddle::Internal::Type::BasePage>, nil] :page
        #
        #   @option req [Class<Straddle::Internal::Type::BaseStream>, nil] :stream
        #
        #   @option req [Straddle::Internal::Type::Converter, Class, nil] :model
        #
        #   @option req [Array<Array<String>>, nil] :security
        #
        # @param opts [Hash{Symbol=>Object}] .
        #
        #   @option opts [String, nil] :idempotency_key
        #
        #   @option opts [Hash{String=>Array<String>, String, nil}, nil] :extra_query
        #
        #   @option opts [Hash{String=>String, nil}, nil] :extra_headers
        #
        #   @option opts [Object, nil] :extra_body
        #
        #   @option opts [Integer, nil] :max_retries
        #
        #   @option opts [Float, nil] :timeout
        #
        # @return [Hash{Symbol=>Object}]
        private def build_request(req, opts)
          method, uninterpolated_path = req.fetch_values(:method, :path)

          path = Straddle::Internal::Util.interpolate_path(uninterpolated_path)

          query = Straddle::Internal::Util.deep_merge(
            req[:query].to_h,
            opts[:extra_query].to_h
          )

          # The client's defaults, its credentials and the operation's own headers each may carry a
          # `cookie`, and a plain merge would let the operation's cookie parameters replace the
          # credential cookie. Those three are merged by cookie name instead; `extra_headers` still
          # replaces the whole header, as it replaces any other.
          sources =
            [@headers, auth_headers_for(req[:security]), req[:headers].to_h].map do
              Straddle::Internal::Util.normalized_headers(_1)
            end
          merged = Straddle::Internal::Util.normalized_headers(*sources)
          # A local rather than an inline block: under a long module name the inline form is broken
          # inside its braces, and the multi-line `{ }` block that leaves is a `Style` offense.
          cookies = sources.map { _1["cookie"] }
          cookie = Straddle::Internal::Util.merge_cookies(*cookies)
          merged["cookie"] = cookie unless cookie.nil?
          headers =
            Straddle::Internal::Util.normalized_headers(merged, opts[:extra_headers].to_h)

          # A generated key goes on every method but `GET`, the HTTP-idempotent ones included: that a
          # method is idempotent by RFC does not make a server's side effects safe to replay. A
          # caller's own key is sent on any method, `GET` too. Built once here, it is resent on retries.
          if @idempotency_header && !headers.key?(@idempotency_header) &&
             (method.to_s.downcase != "get" || opts.key?(:idempotency_key))
            headers[@idempotency_header] = opts.fetch(:idempotency_key) { generate_idempotency_key }
          end

          headers["x-scalar-retry-count"] = "0" unless headers.key?("x-scalar-retry-count")

          timeout = opts.fetch(:timeout, @timeout).to_f.clamp(0..)
          headers["x-scalar-timeout"] = timeout.to_s unless headers.key?("x-scalar-timeout") || timeout.zero?

          headers.reject! { |_, v| v.to_s.empty? }

          body =
            case method
            in :get | :head | :options | :trace
              nil
            else
              Straddle::Internal::Util.deep_merge(*[req[:body], opts[:extra_body]].compact)
            end

          # Generated methods always pass `req[:body]` for operations that define a
          # request body, so only elide the content-type header when the operation
          # has no body at all, not when an optional body param was omitted.
          headers.delete("content-type") if body.nil? && !req.key?(:body)

          url =
            Straddle::Internal::Util.join_parsed_uri(
              @base_url_components,
              {**req, path: path, query: query}
            )
          headers, encoded = Straddle::Internal::Util.encode_content(headers, body)
          {
            method: method,
            url: url,
            headers: headers,
            body: encoded,
            max_retries: opts.fetch(:max_retries, @max_retries),
            timeout: timeout
          }
        end

        # @api private
        #
        # @param headers [Hash{String=>String}]
        # @param retry_count [Integer]
        #
        # @return [Float]
        private def retry_delay(headers, retry_count:)
          asked = self.class.retry_after(headers)
          return asked if asked

          scale = retry_count**2
          jitter = 1 - (0.25 * rand)
          (@initial_retry_delay * scale * jitter).clamp(0, @max_retry_delay)
        end

        # @api private
        #
        # @param request [Hash{Symbol=>Object}] .
        #
        #   @option request [Symbol] :method
        #
        #   @option request [URI::Generic] :url
        #
        #   @option request [Hash{String=>String}] :headers
        #
        #   @option request [Object] :body
        #
        #   @option request [Integer] :max_retries
        #
        #   @option request [Float] :timeout
        #
        # @param redirect_count [Integer]
        #
        # @param retry_count [Integer]
        #
        # @param send_retry_header [Boolean]
        #
        # @raise [Straddle::Errors::APIError]
        # @return [Array(Integer, Net::HTTPResponse, Enumerable<String>)]
        def send_request(request, redirect_count:, retry_count:, send_retry_header:)
          url, headers, max_retries, timeout = request.fetch_values(:url, :headers, :max_retries, :timeout)
          input = {
            **request.except(:timeout),
            deadline: Straddle::Internal::Util.monotonic_secs + timeout
          }

          headers["x-scalar-retry-count"] = retry_count.to_s if send_retry_header

          begin
            status, response, stream = @requester.execute(input)
          rescue Straddle::Errors::APIConnectionError => e
            status = e
          end
          headers = Straddle::Internal::Util.normalized_headers(response&.each_header&.to_h)

          redirect = status.is_a?(Integer) && self.class.redirect?(status, headers: headers)

          case status
          in ..299
            [status, response, stream]
          in Integer if redirect && redirect_count >= self.class::MAX_REDIRECTS
            self.class.reap_connection!(status, stream: stream)

            message = "Failed to complete the request within #{self.class::MAX_REDIRECTS} redirects."
            raise Straddle::Errors::APIConnectionError.new(
              url: url,
              response: response,
              message: message
            )
          in Integer if redirect
            self.class.reap_connection!(status, stream: stream)

            request =
              self.class.follow_redirect(
                request,
                status: status,
                response_headers: headers,
                base_url: @base_url,
                credential_headers: auth_header_keys
              )
            send_request(
              request,
              redirect_count: redirect_count + 1,
              retry_count: retry_count,
              send_retry_header: send_retry_header
            )
          in Straddle::Errors::APIConnectionError if retry_count >= max_retries
            raise status
          # Any other 3xx — a 304 answering a conditional request, a 300, a redirect status without a
          # `location` — is the server's answer rather than a hop, so it fails as a status error, like a 4xx.
          in (300..) if retry_count >= max_retries || !self.class.should_retry?(status, headers: headers)
            # Read only for the error's `body`, so only its first `MAX_ERROR_BODY_BYTES` are kept and
            # the rest is never read: a server cannot make an error cost more than that in memory.
            decoded =
              Kernel.then do
                Straddle::Internal::Util.decode_content(
                  headers,
                  stream: stream,
                  suppress_error: true,
                  truncate_at: Straddle::Internal::Util::MAX_ERROR_BODY_BYTES
                )
              ensure
                self.class.reap_connection!(status, stream: stream)
              end

            raise Straddle::Errors::APIStatusError.for(
              url: url,
              status: status,
              headers: headers,
              body: decoded,
              request: nil,
              response: response
            )
          in 300.. | Straddle::Errors::APIConnectionError
            self.class.reap_connection!(status, stream: stream)

            delay = retry_delay(response || {}, retry_count: retry_count)
            sleep(delay)

            send_request(
              request,
              redirect_count: redirect_count,
              retry_count: retry_count + 1,
              send_retry_header: send_retry_header
            )
          end
        end

        # Execute the request specified by `req`. This is the method that all resource
        # methods call into.
        #
        # @overload request(method, path, query: {}, headers: {}, body: nil, unwrap: nil, page: nil, stream: nil, model: Straddle::Internal::Type::Unknown, options: {})
        #
        # @param method [Symbol]
        #
        # @param path [String, Array<String>]
        #
        # @param query [Hash{String=>Array<String>, String, nil}, nil]
        #
        # @param headers [Hash{String=>String, Integer, Array<String, Integer, nil>, nil}, nil]
        #
        # @param body [Object, nil]
        #
        # @param unwrap [Symbol, Integer, Array<Symbol, Integer>, Proc, nil]
        #
        # @param page [Class<Straddle::Internal::Type::BasePage>, nil]
        #
        # @param stream [Class<Straddle::Internal::Type::BaseStream>, nil]
        #
        # @param model [Straddle::Internal::Type::Converter, Class, nil]
        #
        # @param options [Straddle::RequestOptions, Hash{Symbol=>Object}, nil] .
        #
        #   @option options [String, nil] :idempotency_key
        #
        #   @option options [Hash{String=>Array<String>, String, nil}, nil] :extra_query
        #
        #   @option options [Hash{String=>String, nil}, nil] :extra_headers
        #
        #   @option options [Object, nil] :extra_body
        #
        #   @option options [Integer, nil] :max_retries
        #
        #   @option options [Float, nil] :timeout
        #
        # @raise [Straddle::Errors::APIError]
        # @return [Object]
        def request(req)
          self.class.validate!(req)
          model = req.fetch(:model) { Straddle::Internal::Type::Unknown }
          opts = req[:options].to_h
          unwrap = req[:unwrap]
          Straddle::RequestOptions.validate!(opts)
          request = build_request(req.except(:options), opts)
          url = request.fetch(:url)

          # Don't send the current retry count in the headers if the caller modified the header defaults.
          send_retry_header = request.fetch(:headers)["x-scalar-retry-count"] == "0"
          status, response, stream =
            send_request(request, redirect_count: 0, retry_count: 0, send_retry_header: send_retry_header)

          headers = Straddle::Internal::Util.normalized_headers(response.each_header.to_h)
          # Only an operation declared to return raw bytes reads its body whole; every other buffered
          # body is capped, since the response's own content type cannot be trusted to say which it is.
          decoded =
            Straddle::Internal::Util.decode_content(
              headers,
              stream: stream,
              download: model == StringIO
            )
          case req
          in stream: Class => st
            st.new(
              model: model,
              url: url,
              status: status,
              headers: headers,
              response: response,
              unwrap: unwrap,
              stream: decoded
            )
          in page: Class => page
            page.new(client: self, req: req, headers: headers, page_data: decoded)
          else
            unwrapped = Straddle::Internal::Util.dig(decoded, unwrap)
            Straddle::Internal::Type::Converter.coerce(model, unwrapped)
          end
        end

        # @api private
        #
        # @return [String]
        def inspect
          # rubocop:disable-next Layout/LineLength
          "#<#{self.class.name}:0x#{object_id.to_s(16)} base_url=#{@base_url} max_retries=#{@max_retries} timeout=#{@timeout}>"
        end

        define_sorbet_constant!(:RequestComponents) do
          T.type_alias do
            {
              method: Symbol,
              path: T.any(String, T::Array[String]),
              query: T.nilable(T::Hash[String, T.nilable(T.any(T::Array[String], String))]),
              headers:
                T.nilable(
                  T::Hash[
                    String,
                    T.nilable(T.any(String, Integer, T::Array[T.nilable(T.any(String, Integer))]))
                  ]
                ),
              body: T.nilable(T.anything),
              unwrap:
                T.nilable(
                  T.any(
                    Symbol,
                    Integer,
                    T::Array[T.any(Symbol, Integer)],
                    T.proc.params(arg0: T.anything).returns(T.anything)
                  )
                ),
              page:
                T.nilable(
                  T::Class[
                    Straddle::Internal::Type::BasePage[
                      Straddle::Internal::Type::BaseModel
                    ]
                  ]
                ),
              stream: T.nilable(T::Class[T.anything]),
              model: T.nilable(Straddle::Internal::Type::Converter::Input),
              options: T.nilable(Straddle::RequestOptions::OrHash)
            }
          end
        end
        define_sorbet_constant!(:RequestInput) do
          T.type_alias do
            {
              method: Symbol,
              url: URI::Generic,
              headers: T::Hash[String, String],
              body: T.anything,
              max_retries: Integer,
              timeout: Float
            }
          end
        end
      end
    end
  end
end
