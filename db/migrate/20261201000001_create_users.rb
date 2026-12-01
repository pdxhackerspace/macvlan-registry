class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :email
      t.string :username
      t.string :name
      t.string :oidc_sub
      t.boolean :admin, null: false, default: false
      t.boolean :local, null: false, default: false
      t.datetime :last_login_at
      t.timestamps
    end
    add_index :users, :oidc_sub, unique: true
    add_index :users, 'lower(email)', unique: true, name: 'index_users_on_lower_email'
    add_index :users, :username
  end
end
