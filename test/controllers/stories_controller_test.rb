require "test_helper"

class StoriesControllerTest < ActionDispatch::IntegrationTest
  fixtures :stories, :articles, :videos, :authors, :categories

  DUMMY_IMAGE = Rails.root.join("test", "fixtures", "files", "dummy_video_image.png").freeze

  def self.ensure_dummy_image
    return if File.exist?(DUMMY_IMAGE)
    FileUtils.mkdir_p(File.dirname(DUMMY_IMAGE))
    File.binwrite(DUMMY_IMAGE, "dummy image content for stories controller test")
  end
  ensure_dummy_image

  setup do
    # The top story is the most recent published, slugged, is_top story. Among
    # the fixtures that is story_for_video_intro_rails (2023-02-10), which is
    # more recent than story_for_article_published_tech (2023-01-15).
    @top_story = stories(:story_for_video_intro_rails)
    @draft_story = stories(:story_for_article_draft_lifestyle)

    # The homepage renders the videos rail, whose thumbnails require an
    # attached featured_image on each shown video.
    Video.joins(:story).where(stories: { is_published: true }).find_each do |video|
      next if video.featured_image.attached?
      video.featured_image.attach(io: File.open(DUMMY_IMAGE), filename: "dummy_video_image.png", content_type: "image/png")
      video.save!
    end
  end

  test "should get index and assign homepage collections" do
    get stories_url
    assert_response :success

    assert_equal @top_story, assigns(:top_story), "Incorrect top story assigned"

    assert_not_nil assigns(:recent_stories), "@recent_stories should be assigned"
    assert_not_includes assigns(:recent_stories).map(&:id), @top_story.id,
                        "Top story should be excluded from recent stories"
    assert_not_includes assigns(:recent_stories).map(&:id), @draft_story.id,
                        "Unpublished stories should be excluded from recent stories"

    assert_not_nil assigns(:videos), "@videos should be assigned"
    assert_includes assigns(:videos).map(&:id), videos(:video_intro_rails).id,
                    "Videos list should include a known published video"

    assert_not_nil assigns(:latest_stories_by_category), "@latest_stories_by_category should be assigned"
    category_ids = assigns(:latest_stories_by_category).map { |s| s.storyable.category_id }
    assert_equal category_ids.uniq.count, category_ids.count,
                 "There should be only one latest story per category"
  end

  test "should show a story by slug and assign it" do
    # Requested as JSON: the controller finds the story by slug and assigns it.
    get story_url(@top_story, locale: :en, format: :json)
    assert_response :success
    assert_equal @top_story, assigns(:story), "@story should be assigned correctly"
  end

  test "the story page sends the reader to its video" do
    get story_url(@top_story, locale: :en)
    assert_redirected_to video_url(@top_story.storyable, locale: :en)
    assert_response :moved_permanently
  end

  test "the story page sends the reader to its article, in the URL's language" do
    story = stories(:story_for_article_published_tech)
    get story_url(story, locale: :ja)
    assert_redirected_to article_url(story.storyable, locale: :ja)
    assert_response :moved_permanently
  end

  test "without a locale in the URL the redirect is not permanent and follows the reader's language" do
    get "/stories/#{@top_story.slug}", headers: { "Accept-Language" => "ja" }
    assert_response :found
    assert_redirected_to video_url(@top_story.storyable, locale: :ja)
  end

  test "an article marked published without a publication date is not found" do
    story = stories(:story_for_article_published_tech)
    story.storyable.update_columns(published_at: nil)
    get story_url(story, locale: :en)
    assert_response :not_found
  end

  test "the live story wins over orphans with the same slug, older or newer" do
    # Orphans: stories whose article was deleted. One stored before the live
    # story and one after, so neither row order nor "newest first" alone
    # finds the live one.
    orphan = ->() {
      Story.new(storyable_type: "Article", storyable_id: 0, slug: "shared-slug",
                is_published: true, published_at: 1.day.ago).tap { _1.save!(validate: false) }
    }
    older = orphan.call
    live = Story.create!(storyable: articles(:article_published_tech), slug: "shared-slug",
                         is_published: true, published_at: 1.day.ago)
    newer = orphan.call
    assert_operator older.id, :<, live.id
    assert_operator newer.id, :>, live.id

    get story_url(live, locale: :en, format: :json)
    assert_response :success
    assert_equal live, assigns(:story)
  end

  test "deleting a video deletes its story" do
    video = videos(:video_intro_rails)
    story = video.story
    assert story
    video.destroy!
    assert_not Story.exists?(story.id)
  end

  test "a draft, an archived article's or an orphaned story is not found" do
    get story_url(stories(:story_for_article_draft_lifestyle), locale: :en)
    assert_response :not_found

    get story_url(stories(:story_for_archived_article_as_top), locale: :en)
    assert_response :not_found

    orphan = stories(:story_for_article_published_tech)
    orphan.update_columns(storyable_id: 0)
    get story_url(orphan, locale: :en, format: :json)
    assert_response :not_found
  end

  test "deleting an article deletes its story" do
    article = articles(:article_published_tech)
    assert_difference -> { Story.count }, -1 do
      article.destroy!
    end
  end

  test "an unknown locale in the query doesn't make the redirect permanent" do
    get "/stories/#{@top_story.slug}?locale=fr", headers: { "Accept-Language" => "ja" }
    assert_response :found
    assert_redirected_to video_url(@top_story.storyable, locale: :ja)
    assert_nil cookies[:locale]
  end
end
