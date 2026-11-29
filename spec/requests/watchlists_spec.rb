# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Watchlists', type: :request do
  include ActiveSupport::Testing::TimeHelpers
  let(:user) { create(:user) }

  before do
    sign_in user
  end

  describe 'POST /watchlists' do
    context '有効なパラメータの場合' do
      let(:valid_params) do
        {
          watchlist: {
            title: 'チケット申し込み',
            start_at: 1.day.from_now,
            end_at: 3.days.from_now,
            reception_type: :lottery,
            reception_detail: 'FC先行'
          }
        }
      end

      let(:ending_params) do
        {
          watchlist: {
            title: '東京ドーム公演',
            start_at: 1.day.from_now,
            end_at: 3.days.from_now,
            end_type: :ending,
            ending_notification_enabled: true
          }
        }
      end

      it '予定を1件作成する' do
        expect do
          post watchlists_path, params: valid_params
        end.to change(Watchlist, :count).by(1)
      end

      it '予定一覧へリダイレクトする' do
        post watchlists_path, params: valid_params

        expect(response).to redirect_to(watchlists_path)
      end

      it '終了・終了通知ONで予定を作成できる' do
        post watchlists_path, params: ending_params

        watchlist = Watchlist.last

        expect(watchlist.ending?).to be true
        expect(watchlist.ending_notification_enabled?).to be true
      end
    end

    context '無効なパラメータの場合' do
      let(:invalid_params) do
        {
          watchlist: {
            title: '',
            start_at: 1.day.from_now,
            end_at: 3.days.from_now
          }
        }
      end

      it '予定を作成しない' do
        expect do
          post watchlists_path, params: invalid_params
        end.not_to change(Watchlist, :count)
      end

      it '422を返す' do
        post watchlists_path, params: invalid_params

        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    context '終了日時が過去の場合' do
      let(:ending_with_past_end_at_params) do
        {
          watchlist: {
            title: '配信アーカイブ',
            end_at: 1.day.ago,
            end_type: :ending
          }
        }
      end

      it '終了日時としてエラーメッセージを表示する' do
        post watchlists_path, params: ending_with_past_end_at_params

        expect(response.body).to include('終了日時は未来の日時を選択してください')
      end
    end

    context '終了日時が開始日時以前の場合' do
      let(:ending_before_start_at_params) do
        {
          watchlist: {
            title: '配信アーカイブ',
            start_at: 3.days.from_now,
            end_at: 2.days.from_now,
            end_type: :ending
          }
        }
      end

      it '終了日時としてエラーメッセージを表示する' do
        post watchlists_path, params: ending_before_start_at_params

        expect(response.body).to include('終了日時は開始日時より後の日時を選択してください')
      end
    end

    context 'タグを含む有効なパラメータの場合' do
      let(:valid_params_with_tags) do
        {
          watchlist: {
            title: 'チケット申し込み',
            start_at: 1.day.from_now,
            end_at: 3.days.from_now,
            tag_names: 'ライブ, チケット'
          }
        }
      end

      it 'タグを保存して予定に紐付ける' do
        post watchlists_path, params: valid_params_with_tags

        watchlist = Watchlist.last

        expect(watchlist.tags.pluck(:name)).to contain_exactly(
          'ライブ',
          'チケット'
        )
      end
    end
  end

  describe 'PATCH /watchlists/:id/toggle_completion' do
    context '未完了の予定の場合' do
      let(:watchlist) do
        create(
          :watchlist,
          user: user,
          is_done: false
        )
      end

      it '予定を完了にする' do
        expect do
          patch toggle_completion_watchlist_path(watchlist)
        end.to change { watchlist.reload.is_done }.from(false).to(true)
      end

      it '予定詳細へリダイレクトする' do
        patch toggle_completion_watchlist_path(watchlist)

        expect(response).to redirect_to(watchlist_path(watchlist))
      end

      it '完了したことを通知する' do
        patch toggle_completion_watchlist_path(watchlist)

        expect(flash[:notice]).to eq('予定を完了にしました')
      end
    end

    context '完了した予定の場合' do
      let(:watchlist) do
        create(
          :watchlist,
          user: user,
          is_done: true
        )
      end

      it '予定を未完了に戻す' do
        expect do
          patch toggle_completion_watchlist_path(watchlist)
        end.to change { watchlist.reload.is_done }.from(true).to(false)
      end

      it '未完了に戻したことを通知する' do
        patch toggle_completion_watchlist_path(watchlist)

        expect(flash[:notice]).to eq('予定を未完了に戻しました')
      end
    end

    context '他のユーザーの予定の場合' do
      let(:other_user) { create(:user) }

      let(:other_watchlist) do
        create(
          :watchlist,
          user: other_user,
          is_done: false
        )
      end

      it '完了状態を変更しない' do
        expect do
          patch toggle_completion_watchlist_path(other_watchlist)
        end.not_to(change { other_watchlist.reload.is_done })
      end

      it '予定一覧へリダイレクトする' do
        patch toggle_completion_watchlist_path(other_watchlist)

        expect(response).to redirect_to(watchlists_path)
      end
    end

    context 'ログインしていない場合' do
      let(:watchlist) do
        create(
          :watchlist,
          user: user,
          is_done: false
        )
      end

      it 'ログイン画面へリダイレクトする' do
        sign_out user

        patch toggle_completion_watchlist_path(watchlist)

        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end

  describe 'DELETE /watchlists/:id' do
    let!(:watchlist) do
      create(
        :watchlist,
        user: user
      )
    end

    it '予定を1件削除する' do
      expect do
        delete watchlist_path(watchlist)
      end.to change(Watchlist, :count).by(-1)
    end

    it '予定一覧へリダイレクトする' do
      delete watchlist_path(watchlist)

      expect(response).to redirect_to(watchlists_path)
    end

    context '他のユーザーの予定を削除しようとした場合' do
      let(:other_user) { create(:user) }

      let!(:other_watchlist) do
        create(
          :watchlist,
          user: other_user
        )
      end

      it '他のユーザーの予定を削除しない' do
        expect do
          delete watchlist_path(other_watchlist)
        end.not_to change(Watchlist, :count)

        expect(Watchlist.exists?(other_watchlist.id)).to be true
      end

      it '404を返す' do
        delete watchlist_path(other_watchlist)

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe '認証' do
    context 'ログインしていない場合' do
      it '予定一覧へアクセスするとログイン画面へリダイレクトする' do
        sign_out user

        get watchlists_path

        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end

  describe 'GET /watchlists' do
    context 'ログインしている場合' do
      it '検索フォームが初期状態で折りたたまれている' do
        get watchlists_path

        document = Nokogiri::HTML(response.body)
        details = document.at_css('details')

        expect(details).not_to be_nil
        expect(details['open']).to be_nil
        expect(details.at_css('summary').text).to include('予定を検索・絞り込み')
        expect(details.at_css('form')).not_to be_nil
      end

      it '検索条件と解除リンクが折りたたみの外側に表示される' do
        get watchlists_path, params: {
          title: 'ライブ',
          tag: 'チケット'
        }

        document = Nokogiri::HTML(response.body)
        details = document.at_css('details')
        clear_link = document.css("a[href='#{watchlists_path}']")
                             .find { |link| link.text.include?('解除') }

        expect(details.text).not_to include('検索条件')
        expect(clear_link).not_to be_nil
        expect(clear_link.text).to include('解除')
        expect(clear_link.ancestors).not_to include(details)
      end

      it '自分の予定だけを表示する' do
        own_watchlist = create(
          :watchlist,
          user: user,
          title: 'チケット申し込み'
        )

        other_user = create(:user)

        other_watchlist = create(
          :watchlist,
          user: other_user,
          title: 'グッズ販売'
        )

        get watchlists_path

        expect(response.body).to include(own_watchlist.title)
        expect(response.body).not_to include(other_watchlist.title)
      end

      it 'これからの予定だけを表示し、これまでの足跡は表示しない' do
        future_watchlist = create(
          :watchlist,
          user: user,
          title: 'これからのライブ'
        )

        past_watchlist = create(
          :watchlist,
          user: user,
          title: '過去のライブ',
          is_done: true
        )

        get watchlists_path

        expect(response.body).to include(future_watchlist.title)
        expect(response.body).not_to include(past_watchlist.title)
      end

      it '予定詳細へのリンクに足跡の遷移元情報を付けない' do
        watchlist = create(
          :watchlist,
          user: user,
          title: 'これからのライブ'
        )

        get watchlists_path

        html = Nokogiri::HTML(response.body)
        detail_link = html.at_css("a[href='#{watchlist_path(watchlist)}']")

        expect(detail_link).not_to be_nil
      end
    end

    context 'タグを指定した場合' do
      it '指定したタグの予定だけを表示する' do
        live_watchlist = create(
          :watchlist,
          user: user,
          title: 'ライブ予定'
        )

        goods_watchlist = create(
          :watchlist,
          user: user,
          title: 'グッズ販売'
        )

        live_watchlist.tag_names = 'ライブ'
        live_watchlist.save_tags

        goods_watchlist.tag_names = 'グッズ'
        goods_watchlist.save_tags

        get watchlists_path, params: { tag: 'ライブ' }

        expect(response.body).to include(live_watchlist.title)
        expect(response.body).not_to include(goods_watchlist.title)
      end
    end

    context 'タイトルを指定した場合' do
      it 'タイトルが部分一致する予定だけを表示する' do
        matched_watchlist = create(
          :watchlist,
          user: user,
          title: '東京ドーム公演'
        )

        unmatched_watchlist = create(
          :watchlist,
          user: user,
          title: 'グッズ販売'
        )

        get watchlists_path, params: { title: '東京ドーム' }

        expect(response.body).to include(matched_watchlist.title)
        expect(response.body).not_to include(unmatched_watchlist.title)
      end

      it '他のユーザーの予定は表示しない' do
        own_watchlist = create(
          :watchlist,
          user: user,
          title: '東京ドーム公演'
        )

        other_user = create(:user)

        other_watchlist = create(
          :watchlist,
          user: other_user,
          title: '東京ドーム追加公演'
        )

        get watchlists_path, params: { title: '東京ドーム' }

        expect(response.body).to include(own_watchlist.title)
        expect(response.body).not_to include(other_watchlist.title)
      end
    end

    context 'タイトルとタグを指定した場合' do
      it '両方の条件に一致する予定だけを表示する' do
        matched_watchlist = create(
          :watchlist,
          user: user,
          title: '東京ドーム公演'
        )

        title_only_watchlist = create(
          :watchlist,
          user: user,
          title: '東京ドームグッズ販売'
        )

        tag_only_watchlist = create(
          :watchlist,
          user: user,
          title: '大阪公演'
        )

        matched_watchlist.tag_names = 'ライブ'
        matched_watchlist.save_tags

        title_only_watchlist.tag_names = 'グッズ'
        title_only_watchlist.save_tags

        tag_only_watchlist.tag_names = 'ライブ'
        tag_only_watchlist.save_tags

        get watchlists_path, params: {
          title: '東京ドーム',
          tag: 'ライブ'
        }

        expect(response.body).to include(matched_watchlist.title)
        expect(response.body).not_to include(title_only_watchlist.title)
        expect(response.body).not_to include(tag_only_watchlist.title)
      end

      it '検索条件を予定詳細へのリンクに引き継ぐ' do
        watchlist = create(
          :watchlist,
          user: user,
          title: '東京ドーム公演'
        )

        watchlist.tag_names = 'ライブ'
        watchlist.save_tags

        get watchlists_path, params: {
          title: '東京ドーム',
          tag: 'ライブ'
        }

        html = Nokogiri::HTML(response.body)

        expected_path = watchlist_path(
          watchlist,
          title: '東京ドーム',
          tag: 'ライブ'
        )

        detail_link = html.at_css("a[href='#{expected_path}']")

        expect(detail_link).not_to be_nil
      end
    end
  end

  describe 'GET /watchlists/past' do
    context 'ログインしている場合' do
      it '検索フォームが初期状態で折りたたまれている' do
        get past_watchlists_path

        document = Nokogiri::HTML(response.body)
        details = document.at_css('details')

        expect(details).not_to be_nil
        expect(details['open']).to be_nil
        expect(details.at_css('summary').text).to include('予定を検索・絞り込み')

        search_form = details.at_css('form')

        expect(search_form).not_to be_nil
        expect(search_form['action']).to eq(past_watchlists_path)
        expect(search_form.at_css('input[name="title"]')).not_to be_nil
        expect(search_form.at_css('input[name="tag"]')).not_to be_nil
        expect(search_form.at_css('select[name="year"]')).not_to be_nil
      end

      it '検索条件と解除リンクが折りたたみの外側に表示される' do
        get past_watchlists_path, params: {
          title: 'ライブ',
          tag: 'チケット',
          year: '2026'
        }

        document = Nokogiri::HTML(response.body)
        details = document.at_css('details')
        clear_link = document.css("a[href='#{past_watchlists_path}']")
                             .find { |link| link.text.include?('解除') }

        expect(details.text).not_to include('検索条件')
        expect(clear_link).not_to be_nil
        expect(clear_link.text).to include('解除')
        expect(clear_link.ancestors).not_to include(details)
      end

      it 'これまでの足跡だけを表示し、これからの予定は表示しない' do
        future_watchlist = create(
          :watchlist,
          user: user,
          title: 'これからのライブ'
        )

        past_watchlist = create(
          :watchlist,
          user: user,
          title: '完了したライブ',
          is_done: true
        )

        get past_watchlists_path

        expect(response.body).to include(past_watchlist.title)
        expect(response.body).not_to include(future_watchlist.title)
      end

      it '終了日時を過ぎた未完了の予定を表示する' do
        watchlist = create(
          :watchlist,
          user: user,
          title: '終了したライブ'
        )

        travel_to 4.days.from_now do
          get past_watchlists_path

          expect(response.body).to include(watchlist.title)
        end
      end

      it '予定詳細へのリンクに遷移元の情報を付ける' do
        watchlist = create(
          :watchlist,
          user: user,
          title: '完了したライブ',
          is_done: true
        )

        get past_watchlists_path

        html = Nokogiri::HTML(response.body)
        detail_link = html.at_css("a[href='#{watchlist_path(watchlist, from: 'past')}']")

        expect(detail_link).not_to be_nil
      end

      it '検索条件と並び順を予定詳細へのリンクに引き継ぐ' do
        travel_to Time.zone.local(2025, 1, 1) do
          watchlist = create(
            :watchlist,
            user: user,
            title: '東京ドーム公演',
            start_at: Time.zone.local(2026, 8, 10),
            end_at: Time.zone.local(2026, 8, 10, 23, 59),
            is_done: true
          )

          watchlist.tag_names = 'ライブ'
          watchlist.save_tags

          get past_watchlists_path, params: {
            title: '東京ドーム',
            tag: 'ライブ',
            year: '2026',
            sort: 'asc'
          }

          html = Nokogiri::HTML(response.body)

          expected_path = watchlist_path(
            watchlist,
            title: '東京ドーム',
            tag: 'ライブ',
            year: '2026',
            sort: 'asc',
            from: 'past'
          )

          detail_link = html.at_css("a[href='#{expected_path}']")

          expect(detail_link).not_to be_nil
        end
      end

      it '指定した年の足跡だけを表示する' do
        travel_to Time.zone.local(2025, 1, 1) do
          watchlist2025 = create(
            :watchlist,
            user: user,
            title: '2025年のライブ',
            start_at: Time.zone.local(2025, 8, 10),
            end_at: Time.zone.local(2025, 8, 10, 23, 59),
            is_done: true
          )

          watchlist2026 = create(
            :watchlist,
            user: user,
            title: '2026年のライブ',
            start_at: Time.zone.local(2026, 8, 10),
            end_at: Time.zone.local(2026, 8, 10, 23, 59),
            is_done: true
          )

          get past_watchlists_path, params: { year: '2026' }

          html = Nokogiri::HTML(response.body)

          expect(
            html.at_css("a[href='#{watchlist_path(watchlist2026, year: '2026', from: 'past')}']")
          ).not_to be_nil

          expect(
            html.css("a[href*='/watchlists/#{watchlist2025.id}?']")
          ).to be_empty
        end
      end

      it '古い順を指定すると開始日時が古い予定から表示される' do
        travel_to Time.zone.local(2025, 1, 1) do
          old_watchlist = create(
            :watchlist,
            user: user,
            title: '1月のライブ',
            start_at: Time.zone.local(2025, 1, 10),
            end_at: Time.zone.local(2025, 1, 10, 23, 59),
            is_done: true
          )

          new_watchlist = create(
            :watchlist,
            user: user,
            title: '6月のライブ',
            start_at: Time.zone.local(2025, 6, 10),
            end_at: Time.zone.local(2025, 6, 10, 23, 59),
            is_done: true
          )

          get past_watchlists_path, params: { sort: 'asc' }

          html = Nokogiri::HTML(response.body)
          links = html.css("a[href*='/watchlists/']").map { |link| link['href'] }

          expect(links.index(watchlist_path(old_watchlist, sort: 'asc', from: 'past')))
            .to be < links.index(watchlist_path(new_watchlist, sort: 'asc', from: 'past'))
        end
      end

      it '過去の予定を年月ごとにグループ表示する' do
        travel_to Time.zone.local(2025, 1, 1) do
          september_watchlist = create(
            :watchlist,
            user: user,
            title: '9月のライブ',
            start_at: Time.zone.local(2026, 9, 10),
            end_at: Time.zone.local(2026, 9, 10, 23, 59),
            is_done: true
          )

          october_watchlist = create(
            :watchlist,
            user: user,
            title: '10月のライブ',
            start_at: Time.zone.local(2026, 10, 10),
            end_at: Time.zone.local(2026, 10, 10, 23, 59),
            is_done: true
          )

          get past_watchlists_path

          html = Nokogiri::HTML(response.body)
          sections = html.css('section')

          september_section = sections.find { |section| section.at_css('h2')&.text&.include?('2026年 9月') }
          october_section = sections.find { |section| section.at_css('h2')&.text&.include?('2026年 10月') }

          expect(september_section).not_to be_nil
          expect(october_section).not_to be_nil

          expect(september_section.to_html).to include(
            watchlist_path(september_watchlist, from: 'past')
          )
          expect(october_section.to_html).to include(
            watchlist_path(october_watchlist, from: 'past')
          )
        end
      end

      it '足跡が存在する年だけを選択肢に表示する' do
        travel_to Time.zone.local(2025, 1, 1) do
          create(
            :watchlist,
            user: user,
            start_at: Time.zone.local(2025, 8, 10),
            end_at: Time.zone.local(2025, 8, 10, 23, 59),
            is_done: true
          )

          create(
            :watchlist,
            user: user,
            start_at: Time.zone.local(2026, 8, 10),
            end_at: Time.zone.local(2026, 8, 10, 23, 59),
            is_done: true
          )

          get past_watchlists_path

          html = Nokogiri::HTML(response.body)
          year_options = html.css('select[name="year"] option').map(&:text)

          expect(year_options).to eq(%w[すべての年 2026年 2025年])
        end
      end

      it 'タイトルと年の両方で足跡を絞り込める' do
        travel_to Time.zone.local(2025, 1, 1) do
          watchlist2025 = create(
            :watchlist,
            user: user,
            title: 'グループA ライブ',
            start_at: Time.zone.local(2025, 8, 10),
            end_at: Time.zone.local(2025, 8, 10, 23, 59),
            is_done: true
          )

          matched_watchlist = create(
            :watchlist,
            user: user,
            title: 'グループA イベント',
            start_at: Time.zone.local(2026, 8, 10),
            end_at: Time.zone.local(2026, 8, 10, 23, 59),
            is_done: true
          )

          watchlist_group_b = create(
            :watchlist,
            user: user,
            title: 'グループB ライブ',
            start_at: Time.zone.local(2026, 9, 10),
            end_at: Time.zone.local(2026, 9, 10, 23, 59),
            is_done: true
          )

          get past_watchlists_path, params: { title: 'グループA', year: '2026' }

          html = Nokogiri::HTML(response.body)

          expect(
            html.at_css("a[href='#{watchlist_path(matched_watchlist, title: 'グループA', year: '2026', from: 'past')}']")
          ).not_to be_nil

          expect(
            html.css("a[href*='/watchlists/#{watchlist2025.id}?']")
          ).to be_empty

          expect(
            html.css("a[href*='/watchlists/#{watchlist_group_b.id}?']")
          ).to be_empty
        end
      end
    end
  end

  describe 'GET /watchlists/:id' do
    context '自分の予定の場合' do
      it '予定詳細を表示する' do
        watchlist = create(
          :watchlist,
          user: user,
          title: 'チケット申し込み'
        )

        get watchlist_path(watchlist)

        expect(response).to have_http_status(:ok)
        expect(response.body).to include('チケット申し込み')
      end

      it 'これまでの足跡から開いた場合は足跡への戻るリンクを表示する' do
        watchlist = create(
          :watchlist,
          user: user,
          title: 'チケット申し込み'
        )

        get watchlist_path(watchlist, from: 'past')

        expect(response).to have_http_status(:ok)
        expect(response.body).to include('これまでの足跡へ')
        expect(response.body).to include("href=\"#{past_watchlists_path}\"")

        html = Nokogiri::HTML(response.body)

        mobile_back_link = html.at_css('header a[aria-label="前の画面に戻る"]')
        pc_back_link = html.at_css('div.hidden.md\\:block a')

        expect(mobile_back_link['href']).to eq(past_watchlists_path)
        expect(pc_back_link['href']).to eq(past_watchlists_path)
      end

      it '検索条件と並び順を保持してこれまでの足跡へ戻るリンクを表示する' do
        watchlist = create(
          :watchlist,
          user: user,
          title: '東京ドーム公演'
        )

        get watchlist_path(watchlist), params: {
          from: 'past',
          title: '東京ドーム',
          tag: 'ライブ',
          year: '2026',
          sort: 'asc'
        }

        html = Nokogiri::HTML(response.body)

        mobile_back_link = html.at_css('header a[aria-label="前の画面に戻る"]')
        pc_back_link = html.at_css('div.hidden.md\\:block a')

        expected_path = past_watchlists_path(
          title: '東京ドーム',
          tag: 'ライブ',
          year: '2026',
          sort: 'asc'
        )

        expect(mobile_back_link['href']).to eq(expected_path)
        expect(pc_back_link['href']).to eq(expected_path)
      end

      it '遷移元の指定がない場合はこれからの予定への戻るリンクを表示する' do
        watchlist = create(
          :watchlist,
          user: user,
          title: 'チケット申し込み'
        )

        get watchlist_path(watchlist)

        expect(response).to have_http_status(:ok)
        expect(response.body).to include('これからの予定へ')
        expect(response.body).to include("href=\"#{watchlists_path}\"")

        html = Nokogiri::HTML(response.body)

        mobile_back_link = html.at_css('header a[aria-label="前の画面に戻る"]')
        pc_back_link = html.at_css('div.hidden.md\\:block a')

        expect(mobile_back_link['href']).to eq(watchlists_path)
        expect(pc_back_link['href']).to eq(watchlists_path)
      end

      it '検索条件を保持してこれからの予定へ戻るリンクを表示する' do
        watchlist = create(
          :watchlist,
          user: user,
          title: '東京ドーム公演'
        )

        get watchlist_path(watchlist), params: {
          title: '東京ドーム',
          tag: 'ライブ'
        }

        html = Nokogiri::HTML(response.body)

        mobile_back_link = html.at_css('header a[aria-label="前の画面に戻る"]')
        pc_back_link = html.at_css('div.hidden.md\\:block a')

        expected_path = watchlists_path(
          title: '東京ドーム',
          tag: 'ライブ'
        )

        expect(mobile_back_link['href']).to eq(expected_path)
        expect(pc_back_link['href']).to eq(expected_path)
      end

      it '想定外の遷移元が指定された場合はこれからの予定への戻るリンクを表示する' do
        watchlist = create(
          :watchlist,
          user: user,
          title: 'チケット申し込み'
        )

        get watchlist_path(watchlist, from: 'unknown')

        expect(response).to have_http_status(:ok)
        expect(response.body).to include('これからの予定へ')
        expect(response.body).to include("href=\"#{watchlists_path}\"")

        html = Nokogiri::HTML(response.body)

        mobile_back_link = html.at_css('header a[aria-label="前の画面に戻る"]')
        pc_back_link = html.at_css('div.hidden.md\\:block a')

        expect(mobile_back_link['href']).to eq(watchlists_path)
        expect(pc_back_link['href']).to eq(watchlists_path)
      end
    end

    context '他のユーザーの予定の場合' do
      it '予定一覧へリダイレクトする' do
        other_user = create(:user)
        other_watchlist = create(
          :watchlist,
          user: other_user
        )

        get watchlist_path(other_watchlist)

        expect(response).to redirect_to(watchlists_path)
      end
    end
  end

  describe 'GET /watchlists/:id/share' do
    context '自分の予定の場合' do
      it '共有内容の確認画面を表示する' do
        watchlist = create(
          :watchlist,
          user: user,
          title: 'チケット申し込み'
        )

        get share_watchlist_path(watchlist)

        expect(response).to have_http_status(:ok)
        expect(response.body).to include('共有内容の確認')
        expect(response.body).to include('チケット申し込み')
      end

      it '共有対象の情報だけを表示する' do
        travel_to Time.zone.local(2026, 11, 19, 12, 0) do
          watchlist = create(
            :watchlist,
            user: user,
            title: '東京ドーム公演',
            start_at: Time.zone.local(2026, 11, 20, 17, 0),
            end_at: Time.zone.local(2026, 11, 25, 23, 59),
            reception_type: :lottery,
            reception_detail: 'FC1次',
            url: 'https://example.com',
            memo: '共有しないメモ',
            is_done: true
          )

          watchlist.tag_names = '共有しないタグ'
          watchlist.save_tags

          get share_watchlist_path(watchlist)

          expect(response.body).to include('東京ドーム公演')
          expect(response.body).to include('2026/11/20 17:00')
          expect(response.body).to include('2026/11/25 23:59')
          expect(response.body).to include('抽選')
          expect(response.body).to include('FC1次')
          expect(response.body).to include('https://example.com')

          expect(response.body).not_to include('共有しないメモ')
          expect(response.body).not_to include('共有しないタグ')
          expect(response.body).not_to include('対応済み')
        end
      end

      it '未設定の項目は共有内容に表示しない' do
        travel_to Time.zone.local(2026, 11, 19, 12, 0) do
          watchlist = create(
            :watchlist,
            user: user,
            title: 'グッズ販売',
            start_at: nil,
            end_at: Time.zone.local(2026, 11, 25, 23, 59),
            reception_type: :not_set,
            reception_detail: nil,
            url: 'https://example.com'
          )

          get share_watchlist_path(watchlist)

          document = Nokogiri::HTML(response.body)
          preview = document.at_css('[data-testid="share-preview"]').text

          expect(preview).to include('グッズ販売')
          expect(preview).to include('締切')
          expect(preview).not_to include('開始')
          expect(preview).not_to include('受付')
        end
      end

      it '終了の予定は共有文に終了日時として含める' do
        travel_to Time.zone.local(2026, 11, 19, 12, 0) do
          watchlist = create(
            :watchlist,
            user: user,
            title: '配信アーカイブ',
            end_at: Time.zone.local(2026, 11, 25, 23, 59),
            end_type: :ending
          )

          get share_watchlist_path(watchlist)

          document = Nokogiri::HTML(response.body)
          share_element = document.at_css('[data-controller="share"]')
          share_text = share_element['data-share-text-value']

          expect(share_text).to include('終了：2026/11/25 23:59')
        end
      end
    end

    context '他のユーザーの予定の場合' do
      it '予定一覧へリダイレクトする' do
        other_user = create(:user)
        other_watchlist = create(
          :watchlist,
          user: other_user
        )

        get share_watchlist_path(other_watchlist)

        expect(response).to redirect_to(watchlists_path)
      end
    end
  end

  describe 'GET /watchlists/:id/edit' do
    context '自分の予定の場合' do
      it '編集画面を表示する' do
        watchlist = create(
          :watchlist,
          user: user
        )

        get edit_watchlist_path(watchlist)

        expect(response).to have_http_status(:ok)
      end
    end

    context '他のユーザーの予定の場合' do
      it '予定一覧へリダイレクトする' do
        other_user = create(:user)
        other_watchlist = create(
          :watchlist,
          user: other_user
        )

        get edit_watchlist_path(other_watchlist)

        expect(response).to redirect_to(watchlists_path)
      end
    end
  end
end
