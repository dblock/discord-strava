require 'spec_helper'

describe User do
  describe '#with_strava_error_handler' do
    include_context 'team activation'

    let(:user) { Fabricate(:user) }
    let(:logger) { instance_double(Logger) }

    it 'reports a response-less timeout instead of masking the original error' do
      failure = Faraday::TimeoutError.new('request timed out')
      allow(user).to receive(:logger).and_return(logger)
      expect(logger).to receive(:warn).with(a_string_including(failure.message))
      expect(NewRelic::Agent).to receive(:notice_error).with(
        failure, custom_params: { team: user.team.to_s, response_body: nil, user: user.to_s }
      )

      expect { user.with_strava_error_handler { raise failure } }.not_to raise_error
    end

    it 'keeps the original response body when reporting a Strava error' do
      body = { 'message' => 'Service Unavailable', 'errors' => [] }
      failure = Strava::Errors::Fault.new(503, body: body)
      allow(user).to receive(:logger).and_return(logger)
      expect(logger).to receive(:warn).with(a_string_including(failure.message, body.to_s))
      expect(NewRelic::Agent).to receive(:notice_error).with(
        failure, custom_params: { team: user.team.to_s, response_body: body, user: user.to_s }
      )

      expect { user.with_strava_error_handler { raise failure } }.not_to raise_error
    end

    it 'reports rate limits and re-raises them so callers can back off' do
      response = { status: 429, body: { 'message' => 'Rate Limit Exceeded', 'errors' => [] }, response_headers: {} }
      env = Faraday::Env.from(response)
      env.response = Faraday::Response.new(env)
      failure = Strava::Errors::RatelimitError.new(env, response)
      expect(NewRelic::Agent).to receive(:notice_error).with(
        failure, custom_params: { team: user.team.to_s, response_body: response[:body], user: user.to_s }
      )

      expect { user.with_strava_error_handler { raise failure } }.to raise_error(failure)
    end
  end

  context 'activated team' do
    include_context 'team activation'

    before do
      Timecop.freeze
      allow_any_instance_of(Athlete).to receive(:sync!)
    end

    after do
      Timecop.return
    end

    context 'sync_new_strava_activities!' do
      context 'recent created_at', vcr: { cassette_name: 'strava/user_sync_new_strava_activities', allow_playback_repeats: true } do
        let!(:user) { Fabricate(:user, created_at: DateTime.new(2018, 3, 26), access_token: 'token', token_expires_at: Time.now + 1.day, token_type: 'Bearer') }

        it 'retrieves new activities since created_at' do
          expect {
            user.sync_new_strava_activities!
          }.to change(user.activities, :count).by(3)
        end

        it 'logs and raises errors' do
          allow(UserActivity).to receive(:create_from_strava!) do |_user, _response|
            raise Strava::Errors::Fault.new(404, body: { 'message' => 'Not Found', 'errors' => [{ 'resource' => 'Activity', 'field' => 'id', 'code' => 'not_found' }] })
          end
          expect {
            user.sync_new_strava_activities!
          }.to raise_error(Strava::Errors::Fault)
        end

        it 'sets activities_at to nil without any bragged activity' do
          user.sync_new_strava_activities!
          expect(user.activities_at).to be_nil
        end

        context 'with unbragged activities' do
          let!(:activity) { Fabricate(:user_activity, user:, start_date: DateTime.new(2018, 4, 1)) }

          it 'syncs activities since the first one' do
            expect(user).to receive(:sync_strava_activities!).with({ after: activity.start_date.to_i })
            user.sync_new_strava_activities!
          end
        end

        it 'refreshes the athlete profile before syncing activities' do
          expect(user.athlete).to receive(:sync!).and_return(user.athlete)
          allow(user.strava_client).to receive(:athlete_activities)
          user.send(:sync_strava_activities!, {})
        end

        context 'with activities in user_sync_new_strava_activities.yml across more than 5 days' do
          let(:weather) { Fabricate(:one_call_weather) }
          let(:activities) do
            {
              march_26: { dt: Time.parse('2018-03-26T13:57:15Z'), lat: 40.73115, lon: -74.00686 },
              march_28: { dt: Time.parse('2018-03-29T01:59:40Z'), lat: 40.68294, lon: -73.9147 },
              april_04: { dt: Time.parse('2018-04-01T16:58:34Z'), lat: 40.78247, lon: -73.96003 }
            }
          end

          before do
            # end of first activity in user_sync_new_strava_activities.yml, with two more a few days ago
            Timecop.travel(activities[:april_04][:dt] + 4.hours)
            # april 04: recent under 9 hours
            allow_any_instance_of(OpenWeather::Client).to receive(:one_call).with(
              exclude: %w[minutely hourly daily], lat: activities[:april_04][:lat], lon: activities[:april_04][:lon]
            ).and_return(weather)
            # march 28, historical data within 5 days
            allow_any_instance_of(OpenWeather::Client).to receive(:one_call).with(
              activities[:march_28].merge(exclude: ['hourly'])
            ).and_return(weather)
            # march 26, more than 5 days old, too old
          end

          after do
            Timecop.return
          end

          it 'fetches weather for all activities' do
            expect {
              user.sync_new_strava_activities!
            }.to change(user.activities, :count).by(3)
            expect(user.activities[0].weather).to be_nil
            expect(user.activities[1].weather).not_to be_nil
            expect(user.activities[1].weather.temp).to eq 294.31
            expect(user.activities[2].weather).not_to be_nil
            expect(user.activities[2].weather.temp).to eq 294.31
          end
        end

        context 'sync_and_brag!' do
          it 'syncs and brags' do
            expect_any_instance_of(described_class).to receive(:inform!)
            user.sync_and_brag!
          end

          it 'warns on error' do
            expect_any_instance_of(Logger).to receive(:warn).with(/unexpected error/)
            allow(user).to receive(:sync_new_strava_activities!).and_raise 'unexpected error'
            expect { user.sync_and_brag! }.not_to raise_error
          end

          context 'refresh token' do
            let(:authorization_error) { Strava::Errors::Fault.new(400, body: { 'message' => 'Bad Request', 'errors' => [{ 'resource' => 'RefreshToken', 'field' => 'refresh_token', 'code' => 'invalid' }] }) }

            it 'raises an exception and resets token' do
              allow(user.strava_client).to receive(:paginate).and_raise authorization_error
              expect(user).to receive(:dm_connect!).with('There was a re-authorization problem with Strava. Make sure that you leave the "View data about your private activities" box checked when reconnecting your Strava account.')
              user.sync_and_brag!
              expect(user.access_token).to be_nil
              expect(user.token_type).to be_nil
              expect(user.refresh_token).to be_nil
              expect(user.token_expires_at).to be_nil
              expect(user.connected_to_strava_at).to be_nil
            end
          end

          context 'invalid token' do
            let(:authorization_error) { Strava::Errors::Fault.new(401, body: { 'message' => 'Authorization Error', 'errors' => [{ 'resource' => 'Athlete', 'field' => 'access_token', 'code' => 'invalid' }] }) }

            it 'raises an exception and resets token' do
              allow(user.strava_client).to receive(:paginate).and_raise authorization_error
              expect(user).to receive(:dm_connect!).with('There was an authorization problem with Strava. Make sure that you leave the "View data about your private activities" box checked when reconnecting your Strava account.')
              user.sync_and_brag!
              expect(user.access_token).to be_nil
              expect(user.token_type).to be_nil
              expect(user.refresh_token).to be_nil
              expect(user.token_expires_at).to be_nil
              expect(user.connected_to_strava_at).to be_nil
            end
          end

          context 'read:permission authorization error' do
            let(:authorization_error) { Strava::Errors::Fault.new(401, body: { 'message' => 'Authorization Error', 'errors' => [{ 'resource' => 'AccessToken', 'field' => 'activity:read_permission', 'code' => 'missing' }] }) }

            it 'raises an exception and resets token' do
              allow(user.strava_client).to receive(:paginate).and_raise authorization_error
              expect(user).to receive(:dm_connect!).with('There was an authorization problem with Strava. Make sure that you leave the "View data about your private activities" box checked when reconnecting your Strava account.')
              user.sync_and_brag!
              expect(user.access_token).to be_nil
              expect(user.token_type).to be_nil
              expect(user.refresh_token).to be_nil
              expect(user.token_expires_at).to be_nil
              expect(user.connected_to_strava_at).to be_nil
            end
          end

          it 'uses a lock' do
            user_instance_2 = described_class.find(user._id)
            bragged_activities = []
            allow_any_instance_of(described_class).to receive(:inform!) do |_, args|
              bragged_activities << args[:embeds].first[:title]
              { message_id: 'message', channel_id: 'channel' }
            end
            user.sync_and_brag!
            expect(user_instance_2).to receive(:sync_strava_activities!).with({ after: 1_522_072_635 })
            user_instance_2.sync_and_brag!
            expect(bragged_activities).to eq(['Restarting the Engine', 'First Time Breaking 14'])
          end
        end

        context 'with bragged activities' do
          before do
            user.sync_new_strava_activities!
            allow_any_instance_of(described_class).to receive(:inform!).and_return({ message_id: 'id', channel_id: 'C1' })
            user.brag!
          end

          it 'does not reset activities_at back if the most recent bragged activity is in the past' do
            expect(user.activities_at).not_to be_nil
            past = Time.parse('2012-01-01T12:34Z')
            Fabricate(:user_activity, user:, start_date: past)
            user.brag!
            expect(user.activities_at).not_to eq past
          end

          it 'does not reset activities_at to a date in the future' do
            expect {
              past_date = Time.parse('1999-01-01T12:34Z')
              Timecop.travel(past_date) do
                user.brag!
              end
            }.not_to change(user, :activities_at)
          end

          it 'sets activities_at to the most recent bragged activity' do
            expect(user.activities_at).to eq user.activities.bragged.max(:start_date)
          end

          it 'updates activities since activities_at' do
            expect(user).to receive(:sync_strava_activities!).with({ after: user.activities_at.to_i })
            user.sync_new_strava_activities!
          end

          context 'latest activity' do
            let(:last_activity) { user.activities.bragged.desc(:_id).first }

            before do
              allow(user).to receive(:latest_bragged_activity).and_return(last_activity)
            end

            it 'retrieves last activity details and rebrags it with updated description, device and image' do
              updated_last_activity = last_activity.to_discord
              updated_last_activity[:embeds][0][:description] = "<@#{user.user_id}> 🥇 on #{last_activity.start_date_local_s}\n\ndetailed description"
              updated_last_activity[:embeds][0][:fields] << { inline: true, name: 'Device', value: 'Strava iPhone App' }
              updated_last_activity[:embeds][1] = { image: { url: 'https://dgtzuqphqg23d.cloudfront.net/Bv93zv5t_mr57v0wXFbY_JyvtucgmU5Ym6N9z_bKeUI-128x96.jpg' } }
              expect_any_instance_of(described_class).to receive(:update!).with(
                updated_last_activity,
                last_activity.channel_message
              )
              user.rebrag!
            end

            it 'does not rebrag if the activity has not changed' do
              expect_any_instance_of(described_class).to receive(:update!).once
              2.times { user.rebrag! }
            end
          end

          context 'with an unbragged activity (deleted from Strava)' do
            before do
              user.activities.bragged.each { |a| a.update_attributes!(unbragged_at: Time.now.utc) }
            end

            it 'does not include unbragged activities in latest_bragged_activity' do
              expect(user.send(:latest_bragged_activity)).to be_nil
            end

            it 'does not rebrag the unbragged activity' do
              expect(user).not_to receive(:rebrag_activity!)
              user.rebrag!
            end
          end
        end

        context 'without a refresh token (until October 2019)', vcr: { cassette_name: 'strava/refresh_access_token' } do
          before do
            user.update_attributes!(refresh_token: nil, token_expires_at: nil)
          end

          it 'refreshes access token using access token' do
            user.send(:strava_client)
            expect(user.refresh_token).to eq 'updated-refresh-token'
            expect(user.access_token).to eq 'updated-access-token'
            expect(user.token_expires_at).not_to be_nil
            expect(user.token_type).to eq 'Bearer'
          end
        end

        context 'with an expired refresh token', vcr: { cassette_name: 'strava/refresh_access_token' } do
          before do
            user.update_attributes!(refresh_token: 'refresh_token', token_expires_at: nil)
          end

          it 'refreshes access token' do
            user.send(:strava_client)
            expect(user.refresh_token).to eq 'updated-refresh-token'
            expect(user.access_token).to eq 'updated-access-token'
            expect(user.token_expires_at).not_to be_nil
            expect(user.token_type).to eq 'Bearer'
          end
        end
      end

      context 'old created_at' do
        let!(:user) { Fabricate(:user, created_at: DateTime.new(2018, 2, 1), access_token: 'token', token_expires_at: Time.now + 1.day, token_type: 'Bearer') }

        it 'retrieves multiple pages of activities', vcr: { cassette_name: 'strava/user_sync_new_strava_activities_many' } do
          expect {
            user.sync_new_strava_activities!
          }.to change(user.activities, :count).by(14)
        end
      end

      context 'different connected_to_strava_at includes 8 hours of prior activities' do
        let!(:user) do
          Fabricate(
            :user,
            connected_to_strava_at: DateTime.new(2018, 2, 1) + 8.hours,
            access_token: 'token',
            token_expires_at: Time.now + 1.day,
            token_type: 'Bearer'
          )
        end

        it 'retrieves multiple pages of activities', vcr: { cassette_name: 'strava/user_sync_new_strava_activities_many' } do
          expect {
            user.sync_new_strava_activities!
          }.to change(user.activities, :count).by(14)
        end
      end

      context 'with private activities', vcr: { cassette_name: 'strava/user_sync_new_strava_activities_with_private' } do
        let!(:user) { Fabricate(:user, created_at: DateTime.new(2018, 3, 26), access_token: 'token', token_expires_at: Time.now + 1.day, token_type: 'Bearer') }

        context 'by default' do
          it 'includes private activities' do
            expect {
              user.sync_new_strava_activities!
            }.to change(user.activities, :count).by(4)
            expect(user.activities.select(&:private).count).to eq 2
          end

          it 'does not brag private activities' do
            user.sync_new_strava_activities!
            allow_any_instance_of(UserActivity).to receive(:user).and_return(user)
            expect(user).to receive(:inform!).twice
            5.times { user.brag! }
          end
        end

        context 'with private_activities set to true' do
          before do
            user.update_attributes!(private_activities: true)
          end

          it 'brags private activities' do
            user.sync_new_strava_activities!
            allow_any_instance_of(UserActivity).to receive(:user).and_return(user)
            expect(user).to receive(:inform!).exactly(4).times
            5.times { user.brag! }
          end
        end
      end

      context 'with follower only activities', vcr: { cassette_name: 'strava/user_sync_new_strava_activities_privacy' } do
        let!(:user) { Fabricate(:user, created_at: DateTime.new(2018, 3, 26), access_token: 'token', token_expires_at: Time.now + 1.day, token_type: 'Bearer') }

        context 'by default' do
          it 'includes followers only activities' do
            expect {
              user.sync_new_strava_activities!
            }.to change(user.activities, :count).by(3)
            expect(user.activities.select(&:private).count).to eq 1
            expect(user.activities.map(&:visibility)).to eq %w[everyone only_me followers_only]
          end

          it 'brags follower only activities' do
            user.sync_new_strava_activities!
            allow_any_instance_of(UserActivity).to receive(:user).and_return(user)
            expect(user).to receive(:inform!).twice
            3.times { user.brag! }
          end
        end

        context 'with followers_only_activities set to false' do
          before do
            user.update_attributes!(followers_only_activities: false)
          end

          it 'does not brag follower only activities' do
            user.sync_new_strava_activities!
            allow_any_instance_of(UserActivity).to receive(:user).and_return(user)
            expect(user).to receive(:inform!).once
            3.times { user.brag! }
          end
        end

        context 'with private set to false' do
          before do
            user.update_attributes!(private_activities: false)
          end

          it 'brags follower only activities' do
            user.sync_new_strava_activities!
            allow_any_instance_of(UserActivity).to receive(:user).and_return(user)
            expect(user).to receive(:inform!).twice
            3.times { user.brag! }
          end
        end
      end

      context 'with sync_activities set to false' do
        let!(:user) do
          Fabricate(
            :user,
            connected_to_strava_at: DateTime.new(2018, 2, 1),
            access_token: 'token',
            token_expires_at: Time.now + 1.day,
            token_type: 'Bearer',
            sync_activities: false
          )
        end

        it 'does not retrieve any activities' do
          expect {
            user.sync_new_strava_activities!
          }.not_to change(user.activities, :count)
        end
      end
    end

    context 'guild_owner?' do
      context 'team with both guild_owner_id and bot_owner_id' do
        let!(:team) { Fabricate(:team, guild_owner_id: 'guild_owner_id', bot_owner_id: 'bot_owner_id') }

        it 'returns true if the user is the guild owner' do
          expect(Fabricate(:user, user_id: team.guild_owner_id)).to be_guild_owner
        end

        it 'returns true if the user is the bot owner' do
          expect(Fabricate(:user, user_id: team.bot_owner_id)).to be_guild_owner
        end

        it 'returns false by default' do
          expect(Fabricate(:user)).not_to be_guild_owner
        end
      end

      context 'team with guild_owner_id' do
        let!(:team) { Fabricate(:team, guild_owner_id: 'guild_owner_id', bot_owner_id: nil) }

        it 'returns true if the user is the guild owner' do
          expect(Fabricate(:user, user_id: team.guild_owner_id)).to be_guild_owner
        end

        it 'returns false by default' do
          expect(Fabricate(:user)).not_to be_guild_owner
        end
      end
    end

    context 'brag!' do
      let!(:user) { Fabricate(:user) }

      it 'brags the last unbragged activity' do
        activity = Fabricate(:user_activity, user:)
        expect_any_instance_of(UserActivity).to receive(:brag!).and_return(
          {
            message_id: '1503425956.000247',
            channel_id: 'C1'
          }
        )
        result = user.brag!
        expect(result[:message_id]).to eq '1503425956.000247'
        expect(result[:channel_id]).to eq 'C1'
        expect(result[:activity]).to eq activity
      end
    end

    context 'with a max_activities_per_user_per_day limit' do
      let!(:team) { Fabricate(:team, max_activities_per_user_per_day: 1) }
      let!(:user) { Fabricate(:user, team:) }
      let!(:already_bragged_activity) do
        Fabricate(:user_activity, user:, team:, bragged_at: team.now.beginning_of_day + 1.hour, start_date: 2.hours.ago)
      end
      let!(:pending_activity) { Fabricate(:user_activity, user:, team:, start_date: 1.hour.ago) }

      it 'does not brag more activities that day' do
        expect_any_instance_of(UserActivity).not_to receive(:brag!)
        expect(user.brag!).to be_nil
        expect(pending_activity.reload.bragged_at).to be_nil
      end

      it 'brags the pending activity on the next day' do
        Timecop.travel(team.now + 1.day) do
          expect_any_instance_of(UserActivity).to receive(:brag!).and_return(
            {
              message_id: '1503425956.000247',
              channel_id: 'C1'
            }
          )

          result = user.brag!
          expect(result[:channel_id]).to eq 'C1'
          expect(result[:activity].id).to eq pending_activity.id
        end
      end
    end

    context 'with a max_activities_per_user_per_day limit and team timezone' do
      let!(:team) do
        Fabricate(
          :team,
          timezone: 'Pacific Time (US & Canada)',
          max_activities_per_user_per_day: 1
        )
      end
      let!(:user) { Fabricate(:user, team:) }
      let!(:already_bragged_activity) do
        Fabricate(
          :user_activity,
          user:,
          team:,
          bragged_at: Time.utc(2026, 3, 18, 23, 30, 0),
          start_date: 3.hours.ago
        )
      end
      let!(:pending_activity) { Fabricate(:user_activity, user:, team:, start_date: 2.hours.ago) }

      it 'uses the team timezone when applying the daily limit' do
        Timecop.freeze(Time.utc(2026, 3, 19, 3, 0, 0)) do
          expect_any_instance_of(UserActivity).not_to receive(:brag!)
          expect(user.brag!).to be_nil
          expect(pending_activity.reload.bragged_at).to be_nil
        end
      end
    end

    describe '#inform!' do
      let(:user) { Fabricate(:user, user_id: 'U0HLFUZLJ') }

      it 'sends message to all channels a user is a member of' do
        expect(Discord::Bot.instance).to receive(:send_message).with(user.channel_id, 'message').and_return('id' => 'id', 'channel_id' => 'channel_id')
        expect(user.inform!('message')).to eq(message_id: 'id', channel_id: 'channel_id')
      end
    end

    describe '#left_guild?' do
      let(:user) { Fabricate(:user) }

      it 'returns false when the user is still in the guild' do
        expect(Discord::Bot.instance).to receive(:guild_member).with(user.team.guild_id, user.user_id).and_return({})
        expect(user.left_guild?).to be false
      end

      it 'returns true when Discord reports an unknown member' do
        allow(Discord::Bot.instance).to receive(:guild_member).with(user.team.guild_id, user.user_id)
                                                              .and_raise(DiscordStrava::Error, 'Unknown Member (10007, 404)')
        expect(user.left_guild?).to be true
      end

      it 're-raises other Discord errors' do
        allow(Discord::Bot.instance).to receive(:guild_member).with(user.team.guild_id, user.user_id)
                                                              .and_raise(DiscordStrava::Error, 'Missing Access (50001, 403)')
        expect { user.left_guild? }.to raise_error(DiscordStrava::Error, 'Missing Access (50001, 403)')
      end
    end

    describe '#dm_connect!' do
      let(:user) { Fabricate(:user) }
      let(:url) { "https://www.strava.com/oauth/authorize?client_id=client-id&redirect_uri=https://strada.playplay.io/connect&response_type=code&scope=activity:read_all&state=#{user.id}" }

      it 'uses the default message' do
        expect(user).to receive(:dm!).with(
          {
            content: 'Please connect your Strava account.',
            components: [{
              type: 1,
              components: [{
                label: 'Connect!',
                style: 5,
                type: 2,
                url:
              }]
            }]
          }
        )
        user.dm_connect!
      end

      it 'uses a custom message' do
        expect(user).to receive(:dm!).with(
          {
            content: 'Please reconnect your account.',
            components: [{
              type: 1,
              components: [{
                label: 'Connect!',
                style: 5,
                type: 2,
                url:
              }]
            }]
          }
        )
        user.dm_connect!('Please reconnect your account.')
      end
    end

    context 'sync_strava_activity!', vcr: { cassette_name: 'strava/user_sync_new_strava_activities' } do
      let!(:user) { Fabricate(:user, access_token: 'token', token_expires_at: Time.now + 1.day, token_type: 'Bearer') }

      context 'with a mismatched athlete ID' do
        it 'raises an exception' do
          expect {
            user.sync_strava_activity!('1473024961')
          }.to raise_error(/Activity athlete ID 26462176 does not match/)
        end
      end

      context 'with a matching athlete ID' do
        before do
          user.athlete.athlete_id = '26462176'
        end

        it 'fetches an activity' do
          expect(user.athlete).to receive(:sync!) do
            user.athlete.update_attributes!(firstname: 'Updated', lastname: 'Name')
            user.athlete
          end
          expect {
            user.sync_strava_activity!('1473024961')
          }.to change(user.activities, :count).by(1)
          expect(user.activities.count).to eq 1
          expect(user.reload.athlete.name).to eq 'Updated Name'
        end
      end
    end

    context 'sync_activity_and_brag!' do
      let!(:user) { Fabricate(:user) }
      let(:activity_id) { '1473024961' }

      it 'syncs an activity and brags' do
        expect_any_instance_of(described_class).to receive(:sync_strava_activity!).with(activity_id)
        expect_any_instance_of(described_class).to receive(:brag!)
        user.sync_activity_and_brag!(activity_id)
      end

      pending 'takes a lock'

      context 'when the activity no longer exists on Strava' do
        before do
          allow(user.athlete).to receive(:sync!).and_return(user.athlete)
          allow(user).to receive(:strava_client).and_return(strava_client)
          allow(strava_client).to receive(:activity).with(activity_id).and_raise(Faraday::ResourceNotFound.new('the server responded with status 404 for GET https://www.strava.com/api/v3/activities/1473024961', status: 404))
        end

        let(:strava_client) { instance_double(Strava::Api::Client) }

        it 'does not report an error or create an activity' do
          expect(NewRelic::Agent).not_to receive(:notice_error)
          expect { user.sync_activity_and_brag!(activity_id) }.not_to raise_error
          expect(user.activities.count).to eq 0
        end
      end
    end

    describe '#rebrag_activity!', vcr: { cassette_name: 'strava/user_sync_new_strava_activities' } do
      let!(:user) { Fabricate(:user, access_token: 'token', token_expires_at: Time.now + 1.day, token_type: 'Bearer') }
      let!(:activity) { Fabricate(:user_activity, user:, team: user.team, strava_id: '1473024961') }

      context 'a previously bragged activity' do
        before do
          activity.update_attributes!(
            bragged_at: Time.now.utc,
            channel_message: ChannelMessage.new(channel_id: 'channel1')
          )
        end

        it 'rebrags' do
          expect(user.athlete).to receive(:sync!).and_return(user.athlete)
          expect_any_instance_of(UserActivity).not_to receive(:brag!)
          expect_any_instance_of(UserActivity).to receive(:rebrag!)
          user.rebrag_activity!(activity)
        end

        it 'deletes an activity when it becomes private' do
          user.update_attributes!(private_activities: false)
          detailed_activity = instance_double(Strava::Models::DetailedActivity, id: activity.strava_id)

          expect(user.athlete).to receive(:sync!).and_return(user.athlete)
          expect(user.strava_client).to receive(:activity).with(activity.strava_id).and_return(detailed_activity)
          expect(UserActivity).to receive(:create_from_strava!).with(user, detailed_activity).and_return(activity)
          allow(activity).to receive(:hidden?).and_return(true)
          expect(activity).not_to receive(:rebrag!)
          expect(activity).to receive(:unbrag!).and_return(nil)

          user.rebrag_activity!(activity)
        end
      end

      context 'when the activity no longer exists on Strava' do
        before do
          activity.update_attributes!(bragged_at: Time.now.utc, channel_message: ChannelMessage.new(channel_id: 'channel1'))
          allow(user.athlete).to receive(:sync!).and_return(user.athlete)
          allow(user).to receive(:strava_client).and_return(strava_client)
          allow(strava_client).to receive(:activity).with(activity.strava_id).and_raise(Faraday::ResourceNotFound.new('the server responded with status 404 for GET https://www.strava.com/api/v3/activities/1473024961', status: 404))
        end

        let(:strava_client) { instance_double(Strava::Api::Client) }

        it 'unbrags the activity without reporting an error' do
          expect(NewRelic::Agent).not_to receive(:notice_error)
          expect(user).to receive(:delete!).with(activity.channel_message)
          expect(user.rebrag_activity!(activity)).to be_nil
          expect(activity.reload.unbragged_at).not_to be_nil
          expect(activity.channel_message).to be_nil
        end

        it 'does not look the activity up again' do
          allow(user).to receive(:delete!)
          user.rebrag_activity!(activity)
          expect(user.send(:latest_bragged_activity)).to be_nil
        end
      end

      context 'a new activity' do
        it 'does not rebrag' do
          expect_any_instance_of(UserActivity).not_to receive(:brag!)
          expect_any_instance_of(UserActivity).not_to receive(:rebrag!)
          user.rebrag_activity!(activity)
        end
      end
    end

    describe '#destroy' do
      context 'without an access token' do
        let!(:user) { Fabricate(:user) }

        it 'revokes access token' do
          expect_any_instance_of(Strava::Api::Client).not_to receive(:deauthorize)
          user.destroy
        end
      end

      context 'with an access token' do
        let!(:user) { Fabricate(:user, access_token: 'token', token_expires_at: Time.now + 1.day, token_type: 'Bearer') }

        it 'revokes access token' do
          expect(user.strava_client).to receive(:deauthorize)
            .with(access_token: user.access_token)
            .and_return(Hashie::Mash.new(access_token: user.access_token))
          user.destroy
        end
      end
    end

    describe '#medal_s' do
      let!(:user) { Fabricate(:user) }

      it 'no activities' do
        expect(user.medal_s('Run')).to be_nil
      end

      context 'with an activity' do
        let!(:activity) { Fabricate(:user_activity, user: user) }

        context 'ranked first' do
          before do
            Fabricate(:user_activity, user: Fabricate(:user, team: user.team), distance: activity.distance - 1)
          end

          it 'returns a gold medal' do
            expect(user.medal_s('Run')).to eq '🥇'
          end
        end

        {
          0 => '🥇',
          1 => '🥈',
          2 => '🥉',
          3 => nil
        }.each_pair do |count, medal|
          context "ranked #{count + 1}" do
            before do
              count.times { Fabricate(:user_activity, user: Fabricate(:user, team: user.team), distance: activity.distance + 1) }
            end

            it "returns #{medal}" do
              expect(user.medal_s('Run')).to eq medal
            end
          end
        end
      end

      context 'with an activity of a different type' do
        let!(:activity) { Fabricate(:user_activity, user: user, distance: 1000) }
        let!(:swim_activity) { Fabricate(:swim_activity, user: user, distance: 500) }

        it 'returns gold for Run as it is the only Run' do
          expect(user.medal_s('Run')).to eq '🥇'
        end

        it 'returns gold for Swim as it is the only Swim' do
          expect(user.medal_s('Swim')).to eq '🥇'
        end
      end

      context 'when rank differs between overall and activity type' do
        let!(:user1_run) { Fabricate(:user_activity, user: Fabricate(:user, team: user.team), distance: 3000, type: 'Run') }
        let!(:user2_swim) { Fabricate(:user_activity, user: Fabricate(:user, team: user.team), distance: 2000, type: 'Swim') }
        let!(:user3_run) { Fabricate(:user_activity, user: user, distance: 1000, type: 'Run') }

        it 'returns silver for the second Run activity, ignoring Swim' do
          # overall rank: user1_run (1st), user2_swim (2nd), user3_run (3rd)
          # run rank: user1_run (1st), user3_run (2nd)
          expect(user1_run.user.medal_s('Run')).to eq '🥇'
          expect(user2_swim.user.medal_s('Swim')).to eq '🥇'
          expect(user3_run.user.medal_s('Run')).to eq '🥈'
        end

        it 'returns nil for Swim as the user has no Swim activity' do
          expect(user.medal_s('Swim')).to be_nil
        end

        it 'returns nil for Ride as there are no Ride activities' do
          expect(user.medal_s('Ride')).to be_nil
        end
      end
    end
  end

  describe '#dm!' do
    before do
      allow_any_instance_of(Team).to receive(:activated!)
    end

    let!(:team) { Fabricate(:team, token: 'token', guild_id: 'guild_id') }
    let!(:user) { Fabricate(:user, user_id: '747821172036599899', team:) }

    it 'sends DM', vcr: { cassette_name: 'discord/dm' } do
      expect(user.dm!('test')).to eq(
        channel_id: '1136112917264224338',
        message_id: '1239323411596050564'
      )
    end

    it 'handles 403', vcr: { cassette_name: 'discord/dm_403' } do
      expect { user.dm!('test') }.to raise_error DiscordStrava::Error, 'Cannot send messages to this user (50007, 403)'
    end

    it 'handles 400', vcr: { cassette_name: 'discord/dm_400' } do
      expect { user.dm!('test') }.to raise_error DiscordStrava::Error, 'the server responded with status 400 for POST https://discord.com/api/users/@me/channels ({"recipient_id" => ["Value \"invalid\" is not snowflake."]})'
    end
  end
end
