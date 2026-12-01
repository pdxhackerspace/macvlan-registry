class CreateLeases < ActiveRecord::Migration[8.1]
  def change
    create_table :leases do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.string :hostname
      t.text :note
      t.inet :ipv4_address, null: false
      t.macaddr :mac_address, null: false
      t.datetime :expires_at, null: false
      t.datetime :paused_at
      t.string :request_id
      t.references :api_key, foreign_key: { on_delete: :nullify }
      t.timestamps
    end
    add_index :leases, :ipv4_address, unique: true
    add_index :leases, :mac_address, unique: true
    add_index :leases, :request_id, unique: true
    add_index :leases, :expires_at
  end
end
