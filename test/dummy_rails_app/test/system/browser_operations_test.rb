require "application_system_test_case"

# One test per family of browser operations, to verify with a real browser
# that siyousho records every kind of statement a system test is written with.
# Each top-level statement is one step of the JSON document, and the documents
# these tests have to produce are in test/expected/BrowserOperationsTest/.
class BrowserOperationsTest < ApplicationSystemTestCase
  test "form controls" do
    visit new_order_path
    fill_in "Name", with: "Alice"
    fill_in "Note", with: "Leave it at the door"
    select "Osaka", from: "City"
    select "Chopsticks", from: "Extras"
    select "Sauce", from: "Extras"
    unselect "Chopsticks", from: "Extras"
    choose "Large"
    check "Gift wrap"
    check "Newsletter"
    uncheck "Newsletter"
    attach_file "Receipt", Rails.root.join("test/files/receipt.txt")
    click_on "Place order"
    assert_selector "h1", text: "Order received"
    within_table "Order" do
      assert_selector "tr", text: "Name Alice"
      assert_selector "tr", text: "City Osaka"
      assert_selector "tr", text: "Note Leave it at the door"
      assert_selector "tr", text: "Extras Sauce"
      assert_selector "tr", text: "Size Large"
      assert_selector "tr", text: "Gift wrap yes"
      assert_selector "tr", text: "Newsletter no"
      assert_selector "tr", text: "Receipt receipt.txt: Receipt No. 42"
    end
  end

  test "dialogs" do
    visit dialogs_path
    accept_confirm { click_button "Delete" }
    assert_text "Deleted"
    dismiss_confirm { click_button "Delete" }
    assert_text "Kept"
    accept_alert { click_button "Save" }
    assert_text "Saved"
    accept_prompt(with: "Alice") { click_button "Rename" }
    assert_text "Renamed to Alice"
    message = accept_confirm do
      click_button "Delete"
    end
    assert_equal "Delete the item?", message
  end

  test "mouse and keyboard on found elements" do
    visit elements_path
    find("#menu").hover
    assert_text "Menu is open"
    find_field("Search").send_keys("ruby")
    assert_text "Searching for ruby"
    find_field("Search").set("rails")
    assert_text "Searching for rails"
    find_button("Target").click
    assert_text "Clicked"
    find("#target").double_click
    assert_text "Double clicked"
    find("#target").right_click
    assert_text "Right clicked"
    first("#fruits li").click
    assert_text "Picked apple"
    all("#fruits li").last.click
    assert_text "Picked cherry"
    find("li", text: "banana").click
    assert_text "Picked banana"
    assert_no_text "Picked cherry"
  end

  test "history and scripts" do
    visit root_path
    click_on "About"
    go_back
    assert_current_path root_path
    go_forward
    assert_current_path about_path
    refresh
    assert_text "About This Application"
    execute_script "document.title = 'Changed by a script'"
    assert_title "Changed by a script"
    assert_equal 4, evaluate_script("2 + 2")
  end

  test "windows and frames" do
    visit windows_path
    within_frame "about" do
      assert_text "About This Application"
    end
    help = window_opened_by { click_link "Help" }
    within_window(help) { assert_text "This page opens in a new window." }
    switch_to_window help
    assert_selector "h1", text: "Help"
    switch_to_window windows.first
    help.close
    assert_selector "h1", text: "Windows and frames"
  end

  test "scopes and plain Ruby between operations" do
    names = %w[Alice Bob]
    visit new_order_path
    names.each do |name|
      fill_in "Name", with: name
      assert_field "Name", with: name
    end
    within_fieldset "Delivery" do
      select "Fukuoka", from: "City"
    end
    within "form" do
      click_button "Place order" if has_button?("Place order")
    end
    using_wait_time 5 do
      assert_selector "tr", text: "Name #{names.last}"
    end
    assert_selector "tr", text: "City Fukuoka"
  end
end
