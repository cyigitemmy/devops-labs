mock_provider "docker" {} # no container is made for these tests

variables {
  name        = "trial"
  port        = 8199
  code        = "SCH-0000"
  db_password = "only-for-the-test"
}

run "the_page_is_open_on_this_machine_only" {
  command = plan
  module { source = "./school" }
  assert {
    condition     = one(docker_container.web.ports).ip == "127.0.0.1"
    error_message = "The page must not be open to the whole network."
  }
}

run "a_name_with_a_space_is_refused" {
  command = plan
  module { source = "./school" }
  variables { name = "Girls School" }
  expect_failures = [var.name]
}
