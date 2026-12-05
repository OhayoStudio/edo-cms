require "test_helper"

class Admin::TagsControllerTest < ActionDispatch::IntegrationTest
  setup do
    post session_path, params: { email_address: users(:one).email_address, password: "password" }
  end

  test "the form has a slug field" do
    get edit_admin_tag_path(tags(:tag_ruby))
    assert_response :success
    assert_select "input[name='tag[slug]']"
  end

  test "a Japanese tag is created with the slug typed in" do
    post admin_tags_path, params: { tag: { name: "旅の記録 1ヶ月", slug: "slow-travel-diary" } }
    assert_response :redirect
    assert_equal "slow-travel-diary", Tag.find_by!(name: "旅の記録 1ヶ月").slug
  end

  test "a Japanese tag without a slug is refused with a message" do
    assert_no_difference "Tag.count" do
      post admin_tags_path, params: { tag: { name: "旅の記録 1ヶ月", slug: "" } }
    end
    assert_response :unprocessable_entity
    assert_select "li", /Slug needs at least one letter/
  end

  test "correcting a slug keeps the old address working" do
    tag = Tag.create!(name: "Slow travel", slug: "1x")
    patch admin_tag_path(tag), params: { tag: { slug: "slow-travel-diary" } }
    assert_response :redirect
    assert_equal "slow-travel-diary", tag.reload.slug

    get "/ja/tags/1x"
    assert_redirected_to "/ja/tags/slow-travel-diary"
  end

  test "a failed slug change re-renders a form that still targets the same tag" do
    tag = tags(:tag_ruby)
    other = tags(:tag_rails)
    patch admin_tag_path(tag), params: { tag: { slug: other.slug } }
    assert_response :unprocessable_entity
    # The action carries ?locale=, so match the path up to it.
    assert_select "form[action^='#{admin_tag_path(tag)}?']", count: 1
    assert_select "form[action^='#{admin_tag_path(other)}?']", count: 0
    assert_equal "ruby", tag.reload.slug
    assert_equal other.name, other.reload.name
  end

  test "a Japanese name without digits and without a slug asks for one" do
    assert_no_difference "Tag.count" do
      post admin_tags_path, params: { tag: { name: "旅の記録", slug: "" } }
    end
    assert_response :unprocessable_entity
    assert_select "li", /Slug can't be blank/
    assert_select "input[name='tag[slug]'][aria-invalid=true][aria-describedby=tag_slug_hint]"
  end
end
