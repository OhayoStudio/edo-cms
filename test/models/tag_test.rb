require "test_helper"

class TagTest < ActiveSupport::TestCase
  fixtures :tags, :articles, :authors, :categories # Ensure all necessary fixtures are loaded

  setup do
    # Use a descriptive fixture name, e.g., an active tag.
    @tag = tags(:tag_ruby)

    # For association tests, ensure related fixtures are valid and descriptive.
    @author_for_tag_association = authors(:author_jane)
    @category_for_tag_association = categories(:category_technology)

    # Use a specific article fixture or create one for clarity in association tests.
    @article_for_association = articles(:article_published_tech)
    # Ensure this article is suitable for association (e.g., correct author/category if not set by fixture)
    @article_for_association.update!(
      author: @author_for_tag_association,
      category: @category_for_tag_association
    ) unless @article_for_association.author == @author_for_tag_association && @article_for_association.category == @category_for_tag_association
  end

  # Validations
  test "should be valid with a unique name" do
    tag = Tag.new(name: "A Valid New Unique Tag #{Time.now.to_i}") # Ensure unique name
    assert tag.valid?, "Tag should be valid with a unique name. Errors: #{tag.errors.full_messages.join(", ")}"
  end

  test "should validate presence of name" do
    @tag.name = nil
    assert_not @tag.valid?, "Tag should be invalid without a name"
    assert_includes @tag.errors[:name], "can't be blank"
  end

  test "should validate uniqueness of name" do
    existing_tag_name = @tag.name # @tag is tags(:tag_ruby)
    duplicate_tag = Tag.new(name: existing_tag_name)
    assert_not duplicate_tag.valid?, "Tag with a duplicate name ('#{existing_tag_name}') should be invalid"
    assert_includes duplicate_tag.errors[:name], "has already been taken"
  end

  test "a blank slug is derived from the name" do
    @tag.slug = nil
    @tag.valid?
    assert_equal @tag.name.parameterize, @tag.slug
    assert_empty @tag.errors[:slug], "Slug presence error should not fire"
  end

  test "an explicit slug is normalized and kept" do
    tag = Tag.new(name: "旅の記録", slug: " Slow Travel / Month ")
    assert tag.valid?, tag.errors.full_messages.to_sentence
    assert_equal "slow-travel-month", tag.slug
  end

  test "renaming a tag keeps its slug, so its URL does not move" do
    @tag.update!(name: "Ruby language")
    assert_equal "ruby", @tag.reload.slug
  end

  test "a Japanese name without a slug asks for one" do
    tag = Tag.new(name: "旅の記録")
    assert_not tag.valid?
    assert tag.errors.of_kind?(:slug, :blank)
  end

  test "a slug of digits alone is rejected" do
    tag = Tag.new(name: "旅の記録 1ヶ月")
    assert_not tag.valid?, "the name transliterates to \"1\""
    assert tag.errors.of_kind?(:slug, :needs_a_letter)
  end

  test "a changed slug is kept in the history and still finds the tag" do
    # Created through the model, so its first slug is in the history, as the
    # migration does for existing tags. Fixtures skip that.
    tag = Tag.create!(name: "Slow travel")
    tag.update!(slug: "slow-travel-diary")
    assert_equal tag, Tag.friendly.find("slow-travel")
    assert_equal tag, Tag.friendly.find("slow-travel-diary")
  end

  test "should validate uniqueness of slug" do
    duplicate_slug_tag = Tag.new(name: "Another name", slug: @tag.slug.upcase)
    assert_not duplicate_slug_tag.valid?, "Tag with a duplicate slug ('#{@tag.slug}') should be invalid"
    assert_includes duplicate_slug_tag.errors[:slug], "has already been taken"
  end

  # Associations
  test "should have and belong to many articles" do
    assert_respond_to @tag, :articles, "Tag should respond to :articles"
    assert_respond_to @tag, :article_ids, "Tag should respond to :article_ids helper"

    initial_article_count = @tag.articles.count
    @tag.articles << @article_for_association

    assert_equal initial_article_count + 1, @tag.articles.count, "Article count for tag should increment"
    assert_includes @tag.articles, @article_for_association, "Tag's articles should include the associated article"
    assert_includes @article_for_association.tags, @tag, "Associated article's tags should include the tag"
  end

  # Callbacks
  test "should generate slug from name when name changes on a new record" do
    new_tag_for_slug_test = Tag.new(name: "A Fresh Tag Name For Slug Test #{Time.now.to_i}")
    new_tag_for_slug_test.valid?
    expected_slug = new_tag_for_slug_test.name.parameterize
    assert_equal expected_slug, new_tag_for_slug_test.slug, "Slug was not generated correctly for a new tag"
  end

  test "should not generate new slug if name has not changed" do
    tag_with_stable_slug = Tag.create!(name: "Stable Name Tag For No Slug Change #{Time.now.to_i}")
    original_slug = tag_with_stable_slug.slug

    tag_with_stable_slug.description = "An updated description for stable slug tag, name unchanged."
    tag_with_stable_slug.valid?
    tag_with_stable_slug.save!

    assert_equal original_slug, tag_with_stable_slug.slug, "Slug should not change if name attribute hasn't changed"
  end

  # Scopes
  test "featured scope should return only featured tags" do
    # Assuming tag_ruby and tag_rails are featured: true, tag_javascript is featured: false from fixtures
    featured_tags_scope = Tag.featured
    assert_includes featured_tags_scope, tags(:tag_ruby)
    assert_includes featured_tags_scope, tags(:tag_rails)
    assert_not_includes featured_tags_scope, tags(:tag_javascript)
  end

  test "not_deleted scope should exclude tags with a deleted_at timestamp" do
    # Assuming tag_ruby is not deleted, and tag_deleted is soft-deleted from fixtures
    not_deleted_scope = Tag.not_deleted
    assert_includes not_deleted_scope, tags(:tag_ruby)
    assert_not_includes not_deleted_scope, tags(:tag_deleted)
  end

  test "with_articles scope should return tags associated with at least one article" do
    tag_definitely_with_article = tags(:tag_ruby) # This tag should have articles associated in setup or fixtures
    tag_definitely_with_article.articles << @article_for_association unless tag_definitely_with_article.articles.include?(@article_for_association)

    tag_without_article = Tag.create!(name: "Tag Without Any Articles #{Time.now.to_i}")

    tags_with_articles_scope = Tag.with_articles
    assert_includes tags_with_articles_scope, tag_definitely_with_article, "Scope should include tag associated with an article"
    assert_not_includes tags_with_articles_scope, tag_without_article, "Scope should exclude tag with no articles"
  end

  # Methods
  test "article_count should return the count of published articles associated with the tag" do
    tag_for_article_count_method = tags(:tag_rails) # Use a specific tag
    # Ensure predictable article state for this tag
    tag_for_article_count_method.articles.destroy_all

    author = authors(:author_jane)
    category = categories(:category_programming)

    # Create articles and associate them with the tag
    published_article1 = Article.create!(title: "Published Rails Article 1", author: author, category: category, content: "Content", status: :published, published_at: Time.current, reading_time: 1)
    published_article2 = Article.create!(title: "Published Rails Article 2", author: author, category: category, content: "Content", status: :published, published_at: Time.current, reading_time: 1)
    draft_article = Article.create!(title: "Draft Rails Article", author: author, category: category, content: "Content", status: :draft, reading_time: 1)

    tag_for_article_count_method.articles << published_article1
    tag_for_article_count_method.articles << published_article2
    tag_for_article_count_method.articles << draft_article

    assert_equal 2, tag_for_article_count_method.article_count, "article_count did not return correct number of published articles"
  end

  test "find_by_name_or_slug finds by name, current slug or former slug" do
    tag = Tag.create!(name: "Slow travel")
    assert_equal tag, Tag.find_by_name_or_slug("Slow travel")
    assert_equal tag, Tag.find_by_name_or_slug("SLOW TRAVEL")
    assert_nil Tag.find_by_name_or_slug("Fast travel")

    # Renamed, with a new slug: no name matches any more, so these go
    # through the slug lookup, current and former.
    tag.update!(name: "Kyoto diary", slug: "slow-travel-diary")
    assert_equal tag, Tag.find_by_name_or_slug("Slow Travel Diary"), "by current slug"
    assert_equal tag, Tag.find_by_name_or_slug("Slow travel"), "by former slug"
  end

  test "find_by_name_or_slug never reads a digits-only name as an id" do
    assert_nil Tag.find_by_name_or_slug(tags(:tag_ruby).id.to_s)
  end

  test "a tag can't take another tag's former slug, but can return to its own" do
    first = Tag.create!(name: "Slow travel")
    first.update!(slug: "slow-travel-diary")

    second = Tag.new(name: "Another tag", slug: "slow-travel")
    assert_not second.valid?
    assert second.errors.of_kind?(:slug, :taken)

    first.update!(slug: "slow-travel")
    assert_equal "slow-travel", first.reload.slug
  end

  test "a typed slug that gives nothing is refused, not replaced by the name's" do
    tag = Tag.create!(name: "Slow travel", slug: "slow-travel-diary")
    tag.slug = "スロー"
    assert_not tag.valid?
    assert tag.errors.of_kind?(:slug, :blank)
    # FriendlyId puts the previous slug back after a failed validation, so
    # the form shows it and a second submit keeps it (not the name's slug).
    assert_equal "slow-travel-diary", tag.slug
    assert tag.valid?
    assert_equal "slow-travel-diary", tag.slug
  end

  test "names are unique whatever their case" do
    Tag.create!(name: "Hiking", slug: "hiking-guides")
    duplicate = Tag.new(name: "hiking", slug: "hiking-trails")
    assert_not duplicate.valid?
    assert duplicate.errors.of_kind?(:name, :taken)
  end

  test "taking another tag's current slug gives one error, not two" do
    Tag.create!(name: "Slow travel")
    second = Tag.new(name: "Another tag", slug: "slow-travel")
    assert_not second.valid?
    assert_equal 1, second.errors.where(:slug, :taken).size
  end

  test "find_by_name_or_slug matches a name whatever its case, even with a custom slug" do
    tag = Tag.create!(name: "Hiking", slug: "hiking-guides")
    assert_equal tag, Tag.find_by_name_or_slug("hiking")
  end
end
