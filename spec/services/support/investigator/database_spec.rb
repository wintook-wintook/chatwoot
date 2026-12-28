require 'rails_helper'

# F6: el candado está en la base, no en el modelo. Aquí se intenta escribir, cruzar de empresa y leer lo que no está permitido.
RSpec.describe Support::Investigator::Database do
  let(:account) { create(:account) }
  let(:other) { create(:account) }
  let(:base) { ActiveRecord::Base.connection }
  let(:database) { described_class.new(account) }

  # El rol se crea dentro de la transacción de la prueba: al terminar no queda nada en el servidor.
  def setup_role = described_class.setup!

  # Deja la conexión como durante una consulta, corre algo y lo deshace.
  def inside(table = 'contacts')
    ActiveRecord::Base.transaction(requires_new: true) do
      database.send(:lock_down, Support::Investigator::Catalog.fetch(table))
      yield
      raise ActiveRecord::Rollback
    end
  end

  describe 'candados en la base' do
    before { setup_role }

    it 'el rol queda sin poder entrar ni leer ninguna tabla real' do
      expect(described_class.problems).to eq([])
    end

    it 'avisa si alguien le dio permiso sobre una tabla real' do
      base.execute("GRANT SELECT ON public.users TO #{described_class::ROLE}")
      expect(described_class.problems).to eq(['el rol puede leer users'])
    end

    it 'no puede leer una tabla real, ni la de la misma vista' do
      %w[users access_tokens contacts].each do |table|
        expect { inside { base.select_all("SELECT * FROM public.#{table}") } }.to raise_error(ActiveRecord::StatementInvalid, /permission denied/)
      end
    end

    it 'no puede escribir, borrar ni quitar una tabla' do
      contact = create(:contact, account: account, email: 'rosa@example.com')
      ["UPDATE public.contacts SET name = 'x'", 'DELETE FROM public.contacts', "UPDATE pg_temp.#{described_class::VIEW} SET blocked = true",
       'DROP TABLE public.contacts', 'CREATE TABLE public.robo (id int)'].each do |sql|
        expect { inside { base.execute(sql) } }.to raise_error(ActiveRecord::StatementInvalid, /permission denied|read-only|must be owner/)
      end
      expect(contact.reload.email).to eq('rosa@example.com')
    end

    it 'al terminar, la conexión vuelve a ser la de siempre, también si la consulta falló' do
      user = base.select_value('SELECT current_user')
      database.rows(table: 'contacts')
      expect { database.rows(table: 'contacts', where: [{ 'column' => 'id', 'op' => 'eq', 'value' => 'abc' }]) }
        .to raise_error(Support::Investigator::Denied, /tipo/)
      expect(base.select_value('SELECT current_user')).to eq(user)
      expect(base.select_value('SHOW transaction_read_only')).to eq('off')
      expect(base.select_value("SELECT to_regclass('pg_temp.#{described_class::VIEW}')")).to be_nil
      expect(create(:contact, account: account)).to be_persisted
    end

    it 'corta una consulta que tarda demasiado' do
      stub_const("#{described_class}::TIMEOUT_MS", 50)
      entry = Support::Investigator::Catalog.fetch('contacts')
      expect { database.send(:read, entry, 'SELECT pg_sleep(2)') }.to raise_error(Support::Investigator::Denied, /tardó/)
    end
  end

  describe 'solo lo de la empresa' do
    before { setup_role }

    it 'nunca devuelve renglones de otra, aunque se pida su id' do
      mine = create(:contact, account: account)
      foreign = create(:contact, account: other)
      expect(database.rows(table: 'contacts').pluck('id')).to eq([mine.id])
      expect(database.rows(table: 'contacts', where: [{ 'column' => 'id', 'op' => 'eq', 'value' => foreign.id }])).to eq([])
      expect(database.count(table: 'contacts').first['total']).to eq(1)
    end

    it 'también en las tablas que no llevan el número de empresa' do
      mine = create(:inbox, account: account)
      person = create(:user, account: account)
      stranger = create(:user, account: other)
      create(:inbox_member, inbox: mine, user: person)
      create(:inbox_member, inbox: create(:inbox, account: other), user: stranger)
      expect(database.rows(table: 'inbox_members').pluck('user_id')).to eq([person.id])
      expect(database.rows(table: 'users').pluck('id')).to eq([person.id])
      expect(database.rows(table: 'accounts').pluck('id')).to eq([account.id])
    end

    it 'todas las tablas del catálogo se pueden leer con sus columnas' do
      Support::Investigator::Catalog.all.each_key do |table|
        expect { database.rows(table: table, limit: 1) }.not_to raise_error, table
      end
    end
  end

  describe 'lo que se puede pedir' do
    before { setup_role }

    it 'rechaza tablas y columnas fuera de la lista' do
      expect { database.rows(table: 'access_tokens') }.to raise_error(Support::Investigator::Denied)
      expect { database.rows(table: 'contacts; DROP TABLE users') }.to raise_error(Support::Investigator::Denied)
      expect { database.rows(table: 'users', columns: %w[encrypted_password]) }.to raise_error(Support::Investigator::Denied)
      expect { database.rows(table: 'users', where: [{ 'column' => 'email', 'op' => 'contains', 'value' => 'a' }]) }
        .to raise_error(Support::Investigator::Denied)
      expect { database.rows(table: 'users', order: '-tokens') }.to raise_error(Support::Investigator::Denied)
      expect { database.count(table: 'users', group_by: 'email') }.to raise_error(Support::Investigator::Denied)
      expect { database.rows(table: 'contacts', where: [{ 'column' => 'id', 'op' => '= 1 OR 1', 'value' => 1 }]) }
        .to raise_error(Support::Investigator::Denied)
    end

    it 'un valor con SQL adentro es solo texto' do
      create(:label, account: account, title: 'ventas')
      create(:label, account: other, title: 'ajena')
      evil = "x' OR '1'='1"
      expect(database.rows(table: 'labels', where: [{ 'column' => 'title', 'op' => 'eq', 'value' => evil }])).to eq([])
      expect(database.rows(table: 'labels', where: [{ 'column' => 'title', 'op' => 'in', 'value' => ['ventas', evil] }]).size).to eq(1)
      expect(database.rows(table: 'labels', where: [{ 'column' => 'title', 'op' => 'contains', 'value' => '%' }])).to eq([])
    end

    it 'los estados van y vienen con su nombre, y hay tope de renglones' do
      conversation = create(:conversation, account: account)
      create(:message, account: account, conversation: conversation, message_type: :outgoing, status: :failed)
      failed = database.rows(table: 'messages', columns: %w[status message_type],
                             where: [{ 'column' => 'status', 'op' => 'eq', 'value' => 'failed' }])
      expect(failed).to match([{ 'id' => Integer, 'status' => 'failed', 'message_type' => 'outgoing' }])
      expect(database.count(table: 'messages', group_by: 'status')).to include('status' => 'failed', 'total' => 1)
      create_list(:label, 3, account: account)
      stub_const("#{described_class}::LIMIT", 2)
      expect(database.rows(table: 'labels', limit: 5000).size).to eq(2)
    end
  end

  it 'sin el rol preparado no lee nada' do
    allow(described_class).to receive(:role?).and_return(false)
    expect { database.rows(table: 'contacts') }.to raise_error(Support::Investigator::NotReady)
  end
end
