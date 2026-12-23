require "roda"
class App < Roda
  plugin :json
  route do |r|
    r.get "users", Integer do |uid|
      {id: uid, name: "user#{uid}", email: "user#{uid}@example.com", tags: ["a", "b"]}
    end
  end
end
run App.freeze.app
