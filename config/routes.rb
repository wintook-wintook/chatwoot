Rails.application.routes.draw do
  # AUTH STARTS
  mount_devise_token_auth_for 'User', at: 'auth', controllers: {
    confirmations: 'devise_overrides/confirmations',
    passwords: 'devise_overrides/passwords',
    sessions: 'devise_overrides/sessions',
    token_validations: 'devise_overrides/token_validations',
    omniauth_callbacks: 'devise_overrides/omniauth_callbacks'
  }, via: [:get, :post]

  ## renders the frontend paths only if its not an api only server
  if ActiveModel::Type::Boolean.new.cast(ENV.fetch('CW_API_ONLY_SERVER', false))
    root to: 'api#index'
  else
    root to: 'dashboard#index'

    get '/app', to: 'dashboard#index'
    # Portal de Dali en el teléfono (dirección corta para compartir)
    get '/dali', to: redirect('/app/dali')
    get '/app/*params', to: 'dashboard#index'
    get '/app/accounts/:account_id/settings/inboxes/new/twitter', to: 'dashboard#index', as: 'app_new_twitter_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/microsoft', to: 'dashboard#index', as: 'app_new_microsoft_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/tiktok', to: 'dashboard#index', as: 'app_new_tiktok_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_tiktok_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/:inbox_id', to: 'dashboard#index', as: 'app_tiktok_inbox_settings'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_twitter_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_email_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/new/instagram', to: 'dashboard#index', as: 'app_new_instagram_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_instagram_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/:inbox_id', to: 'dashboard#index', as: 'app_email_inbox_settings'

    resource :widget, only: [:show]
    namespace :survey do
      resources :responses, only: [:show]
    end
    resource :slack_uploads, only: [:show]
  end

  get '/api', to: 'api#index'
  get '/app_version', to: 'app_versions#show' # Dali y Mi ruta: ¿hay versión nueva? (2026-11-30)
  namespace :api, defaults: { format: 'json' } do
    namespace :v1 do
      # ----------------------------------
      # start of account scoped api routes
      resources :accounts, only: [:create, :show, :update] do
        member do
          post :update_active_at
          get :cache_keys
        end

        scope module: :accounts do
          # KANBAN0725
          resources :kanban_type_processes do
            get :conversation_kanban_info, on: :collection, path: 'conversation/:conversation_id/kanban_info'
            get :funnel_metrics, on: :member # Embudo de contactos E3
            resources :kanban_processes do
              member do
                patch :reorder
              end
            end
          end
          resources :kanban_processes, only: [:destroy]
          # KANBAN0725
          namespace :actions do
            resource :contact_merge, only: [:create]
          end
          resource :bulk_actions, only: [:create]
          resources :agents, only: [:index, :create, :update, :destroy] do
            post :bulk_create, on: :collection
          end
          # Cuentas alternas (2026-12-18): desde la principal y, dentro de la alterna, la entrada con su rol
          resources :alternate_accounts, only: [:index, :create, :update, :destroy]
          resource :alternate_entry, only: [:show, :create]
          # Liga de prueba de un agente (2026-12-18): «Compartir prueba» en el probador
          resources :agent_demo_links, only: [:index, :create, :update]
          # Plan-Roles-Permisos — Ajustes › Roles
          resources :access_roles, only: [:index, :update] do
            post :restore, on: :member
          end
          # Plan-Trabajo-Campo R4 — equipos del cliente y mantenimientos recurrentes
          resources :customer_assets, only: [:index, :show, :create, :update] do
            get :lookup, on: :collection # Plan-Servicio-Taller-Equipos T1 — por su identificador (placas, serie)
            get :list, on: :collection # Servicio › Equipos: los de todos los clientes
          end
          # Plan-Servicio-Taller-Equipos — tipos de equipo (Catálogos), «Activar taller» y recibir un equipo
          resources :equipment_types, only: [:index, :create, :update, :destroy] do
            post :setup, on: :collection
          end
          resources :workshop_receptions, only: [:create]
          resource :ai_courtesy, only: [:show, :create], controller: 'ai_courtesy' # IA de cortesía, una vez (2026-12-16)
          # Plan-Constructor-CRM — «Construye tu Kontrolya con Dali»
          resource :crm_builder, only: [:show], controller: 'crm_builder' do
            post :messages
            patch :plan
            post :build
            post :undo
            post :reset
          end
          # Informes › Análisis de conversaciones: equipo, una persona o comparar (Cases::Ai::ReviewAccess)
          resource :attention_report, only: [:show] # Informes › Por usuario (Reports::AttentionByUser)
          resources :conversation_reviews, only: [:create] do
            get :options, on: :collection
            get :unattended, on: :collection # «Sin atender ahora» (2026-12-08)
          end
          # Plan-Venta-Unidades U1 — tipos de unidad (Catálogos) e Inventario de unidades (Ventas)
          # Plan-Agenda-Citas — tipos de cita (base) y horarios por persona, recursos y reportes (Agenda avanzada)
          resources :appointment_types, only: [:index, :create, :update, :destroy] do
            collection do
              post :import
              put :schedules
              put :resources
              get :report
              post :book
              post :mark
            end
            member { get :slots }
          end
          # Plan-Encuestas — catálogo, disparadores, respuestas, mandar a mano y resultados (módulo surveys)
          resources :surveys, only: [:index, :create, :update, :destroy] do
            collection { match :settings, via: %i[get patch] }
            member { put :triggers }
          end
          resources :survey_responses, only: [:index, :create] do
            collection do
              post :invite
              post :diagnosis
              get :results
            end
          end
          resources :unit_types, only: [:index, :create, :update, :destroy]
          resources :inventory_units, only: [:index, :show, :create, :update, :destroy] do
            collection do
              get :export
              post :import
            end
            member do
              post :photos
              delete 'photos/:photo_id', action: :remove_photo, as: :remove_photo
              post 'photos/:photo_id/cover', action: :cover_photo, as: :cover_photo
            end
          end
          resources :maintenance_plans, only: [:index, :create, :update, :destroy] do
            post :generate, on: :member
          end
          # Plan-Eventos E1 — eventos y su lista de contactos con estado
          # Portal del cliente — el enlace de una organización o contacto (tareas con el cliente)
          resource :client_portal_link, only: [:show, :create] do
            post :renew
            post :disable
          end
          resources :events, only: [:index, :show, :create, :update, :destroy] do
            # Captar en la expo «acercando el celular» (etiqueta NFC)
            resources :capture_links, only: [:index, :create, :destroy], controller: 'event_capture_links'
            member do
              post :close
              post :reopen
              get :attendees
              post :add_attendees
              post :add_segment
              post :update_attendee
              post :remove_attendee
              post :import
            end
            collection do
              get :template
              get :for_contact
            end
          end
          # Plan-Organizaciones O1 — prospectos y clientes con sus contactos
          resources :organizations, only: [:index, :show, :create, :update, :destroy] do
            member do
              get :summary
              post :change_stage
              post :add_contact
              post :remove_contact
              post :case_tickets, to: 'organization_case_tickets#create' # un caso solo de la organización (2026-12-07)
            end
            collection do
              get :suggestions
              post :apply_suggestions
              get :metrics
              get :change_preview
              post :change_contact
              get :template
              get :export
              post :import
            end
            # Migración CRM Zeus F2 — domicilio y consignatarios de la organización
            resources :addresses, only: [:index, :create, :update, :destroy], controller: 'organization_addresses'
            # CrmZeus E3 — mandar el cliente a Kontrolya CRM Administrativo después de guardarlo (y «Reintentar»)
            resource :crmzeus_sync, only: [:create], controller: 'organization_crmzeus'
          end
          # Plan-Contratos R1 — servicios recurrentes del cliente
          resources :contract_types, only: [:index, :create, :update]
          resources :contracts, only: [:index, :create, :update] do
            member do
              post :register_payment
              post :renew
              post :cancel
              post :reactivate
            end
            collection do
              get :template
              post :import
            end
          end
          # Plan-Trabajo-Campo R3 — despacho
          resource :field_dispatch, only: [:show], controller: 'field_dispatch' do
            post :move_visit
            post :assign
          end
          # Plan-Trabajo-Campo R2 — portal del técnico
          resources :field_visits, only: [:index, :show] do
            get :history, on: :collection
            member do
              post :on_my_way
              post :arrive
              post :finish
              post :send_to_technician
            end
          end
          # Plan-Catalogo-Cotizaciones V1 — Ventas › Cotizaciones
          # Cotizaciones › Formatos (y los datos de la empresa para el encabezado)
          resources :quote_formats, only: [:index, :create, :update, :destroy] do
            collection do
              patch :company
              post :company_logo
              delete :company_logo, action: :remove_company_logo
              post :preview
              post :pdf_preview
              post :import # (file) el .json que bajó «Exportar» (en esta u otra cuenta)
            end
            member do
              post :duplicate
              post :export # (settings, name, logo, company) → el .json del formato
              post :logo
              delete :logo, action: :remove_logo
            end
          end
          # Catálogos › Condiciones de pago
          resources :payment_terms, only: [:index, :create, :update, :destroy] do
            post :presets, on: :collection
          end
          resources :general_conditions, only: [:index, :create, :update, :destroy] # Catálogos › Condiciones generales
          resources :quotes, only: [:index, :show, :create, :update, :destroy] do
            get :summary, on: :collection
            # lo que la cotización nueva toma del cliente: retenciones (persona moral) y su condición de pago
            get :withholdings_default, on: :collection
            member do
              post :transition
              post :new_version
              post :link_opportunity
              post :deliver
            end
            # Plan-Organizador-Sectores F1.6 — cobro por hitos
            resources :quote_milestones, only: [], path: 'milestones' do
              collection do
                get '', action: :index
                put '', action: :update
              end
              member do
                post :due
                post :pay
              end
            end
          end
          # CrmZeus O1 — organizaciones (clientes / prospectos), consignatarios y catálogos
          namespace :crm do
            resources :organizations, only: [:index, :show, :create, :update, :destroy] do
              post :convert, on: :member
              resources :consignees, only: [:index, :create, :update, :destroy]
              # CrmZeus C1 — contactos de Wintook ligados (:id = contact_id)
              resources :contacts, only: [:index, :create, :destroy], controller: 'organization_contacts' do
                get :search, on: :collection
              end
            end
            resource :catalogs, only: [:show]
            resources :lookups, only: [:index, :create, :update, :destroy]
            resources :sellers, only: [:index, :create, :update, :destroy]
            resources :currencies, only: [:index, :create, :update, :destroy]
            resources :payment_terms, only: [:index, :create, :update, :destroy]
            resources :countries, only: [:index, :create, :update, :destroy]
            resources :states, only: [:index, :create, :update, :destroy]
            # CrmZeus A1 — artículos y sus catálogos
            resources :articles, only: [:index, :show, :create, :update, :destroy] do
              member do
                post :catalog
                post :image
                delete :image
              end
            end
            resources :article_lines, only: [:index, :create, :update, :destroy]
            resources :units, only: [:index, :create, :update, :destroy]
            resources :taxes, only: [:index, :create, :update, :destroy]
            resources :warehouses, only: [:index, :create, :update, :destroy] # CrmZeus K0.1
            resources :characteristics, only: [:index, :create, :update, :destroy] # CrmZeus K0.3
            resources :cities, only: [:index, :create, :update, :destroy]
            # CrmZeus Q1 — cotizaciones y series de folio por agente
            resources :quotes, only: [:index, :new, :show, :create, :update] do
              post :calculate, on: :collection
              member do
                post :status
                post :duplicate
              end
            end
            resources :quote_series, only: [:index, :create, :update, :destroy]
            # CrmZeus Q3.1 — parámetros de la cuenta
            resource :settings, only: [:show, :update]
            # CrmZeus S1 — sincronización desde el ERP
            get 'sync/catalogs', to: 'sync#catalogs'
            put 'sync/catalogs/:section', to: 'sync#write_catalog'
            get 'sync/sellers', to: 'sync#sellers'
            put 'sync/sellers', to: 'sync#update_sellers'
            get 'sync/articles/filters', to: 'sync#article_filters'
            get 'sync/articles', to: 'sync#articles'
            put 'sync/articles/:section', to: 'sync#write_article', constraints: { section: /articles|retired_articles/ }
            get 'sync/customers', to: 'sync#customers' # S3
            put 'sync/customers/:section', to: 'sync#write_customer', constraints: { section: /customers|retired_customers/ }
            post 'sync/unlink', to: 'sync#unlink'
          end
          # Productos y servicios › Parámetros: categorías, impuestos y unidades
          get 'catalog_parameters', to: 'catalog_parameters#index'
          post 'catalog_parameters/:list', to: 'catalog_parameters#create'
          patch 'catalog_parameters/:list/:id', to: 'catalog_parameters#update'
          delete 'catalog_parameters/:list/:id', to: 'catalog_parameters#destroy'
          # Plan-Catalogo-Cotizaciones C1 — Ventas › Catálogo
          resources :uncatalogued_items, only: [:create] # cotización › «Nuevo no catalogado» (2026-12-08)
          resources :catalog_items, only: [:index, :create, :update] do
            collection do
              get :categories
              get :export
              post :import
            end
            member do
              post :image
              delete :image, action: :remove_image
              post :catalog, action: :mark_catalogued # Migración CRM Zeus: «por catalogar» → catalogado
            end
          end
          resources :agent_bots, only: [:index, :create, :show, :update, :destroy] do
            delete :avatar, on: :member
          end
          resources :contact_inboxes, only: [] do
            collection do
              post :filter
            end
          end
          resources :assignable_agents, only: [:index]
          resource :audit_logs, only: [:show]
          resources :callbacks, only: [] do
            collection do
              post :register_facebook_page
              get :register_facebook_page
              post :facebook_pages
              post :reauthorize_page
            end
          end
          resources :canned_responses, only: [:index, :create, :update, :destroy] do
            # proyecto@respuestas_predefinidas R1: meterlas a la fuente de datos (una o hasta 20)
            post :vectorize, on: :member
            post :vectorize, on: :collection, action: :vectorize_many
            post :destroy_many, on: :collection
            post :assign_kind, on: :collection # proyecto@predefinidas_que_contestan
            # proyecto@arreglar_predefinidas
            get :fix, on: :member, to: 'canned_response_fixes#latest', as: :latest_fix
            post :fix, on: :member, to: 'canned_response_fixes#create_oversize'
          end
          resources :canned_response_fixes, only: [:index, :show, :create] do
            collection do
              post :resolve_preview
              post :bulk_writing
            end
            member do
              post :check
              post :apply
              post :discard
              post :undo
            end
          end
          # proyecto@auditoria_predefinidas
          resource :canned_response_audit, only: [:show, :create] do
            patch 'findings/:finding_id', action: :update_finding, as: :finding
            post 'findings/:finding_id/keep', action: :keep, as: :keep_finding
          end
          # Sinónimos nativos (esquema legacy wintook; reemplaza al servicio WINTOOK_BOT)
          resources :palabras_sinonimos, only: [:index, :create, :update, :destroy]
          resources :sinonimos_semanticos, only: [:index]
          # diag/llamadas_whatsapp (F4): el «cliente simulado» (solo con la Meta simulada)
          resource :whatsapp_call_simulator, only: [], controller: 'whatsapp_call_simulator' do
            get :inboxes
            get :signals
            post :call
            post :answer
            post :hangup
            post :permission
          end
          # diag/llamadas_whatsapp (F3): contestar, rechazar, colgar y llamar
          resources :whatsapp_calls, only: [:show] do
            member do
              post :accept
              post :reject
              post :terminate
              post :upload_recording
            end
            collection do
              post :initiate
            end
          end
          # Probador de agentes (Agentes IA › Probador): motor 1.0 y 2.0, entrenador, lotes y bitácora
          get 'agent_tester/agents', to: 'agent_tester#agents'
          post 'agent_tester/agents/:template_id/testing', to: 'agent_tester#testing'
          post 'agent_tester/sessions', to: 'agent_tester#start'
          get 'agent_tester/sessions/:conversation_id', to: 'agent_tester#show'
          post 'agent_tester/sessions/:conversation_id/say', to: 'agent_tester#say'
          post 'agent_tester/sessions/:conversation_id/feedback', to: 'agent_tester#feedback'
          post 'agent_tester/sessions/:conversation_id/save_case', to: 'agent_tester#save_case'
          post 'agent_tester/apply', to: 'agent_tester#apply'
          post 'agent_tester/fix_source', to: 'agent_tester#fix_source'
          post 'agent_tester/fix_kind', to: 'agent_tester#fix_kind' # proyecto@predefinidas_que_contestan
          post 'agent_tester/fix_start', to: 'agent_tester#fix_start'
          post 'agent_tester/fix_purpose', to: 'agent_tester#fix_purpose' # «¿Qué hay aquí?» de una fuente
          get 'agent_tester/logs', to: 'agent_tester#logs'
          post 'agent_tester/logs/:id/retest', to: 'agent_tester#retest'
          post 'agent_tester/sessions/:conversation_id/good', to: 'agent_tester#good' # revisión aparte de la prueba
          get 'agent_tester/review', to: 'agent_tester_reviews#index'
          get 'agent_tester/review/:conversation_id', to: 'agent_tester_reviews#show'
          post 'agent_tester/logs/retest_group', to: 'agent_tester_reviews#retest_group'
          post 'agent_tester/logs/:id/dismiss', to: 'agent_tester_reviews#dismiss'
          post 'agent_tester/logs/:id/rediagnose', to: 'agent_tester_reviews#rediagnose'
          get 'agent_tester/sessions/:conversation_id/history', to: 'agent_tester#history'
          resources :agent_test_batches, only: [:index, :create, :update, :destroy] do
            collection do
              get 'runs(/:run_id)', action: :runs
              post :run_corrections
              post :import # proyecto@predefinidas_que_contestan
              post :import_pila
            end
            member do
              post :run
              post :compare
              post :cases, action: :add_case
              patch 'cases/:case_id', action: :update_case
              delete 'cases/:case_id', action: :remove_case
            end
          end
          # Motor 2.0 de Agentes a medida (Plan-Motor-Agentes.md §11.11): su ficha, probador y versiones
          resources :motor2_agents, only: [:show, :create, :update] do
            collection do
              get :options
              post :test
              get :convertible
              post :convert
              post :correct_message
            end
            member do
              post :back_to_v1
              get :readiness
              post :activate
              get :versions
              post :restore
            end
            resources :tests, only: [:index, :create, :destroy], controller: 'motor2_tests' do
              collection do
                post :run
                post :correct
                post :fix_source
              end
            end
          end
          resources :tracking_templates, only: [:index, :show, :create, :update, :destroy] do # proyecto@tracking_templates
            collection do
              get :calendar_integrations
              get :section_titles # proyecto@asistente_agentes_ia — sugerencias del formulario por secciones
              get :route_catalog # proyecto@asistente_agentes_ia — las ramas que la cuenta ya escribió
              get :section_catalog # proyecto@asistente_agentes_ia — las secciones enteras que ya escribió
              post :training_preview # proyecto@asistente_agentes_ia — texto ↔ bloques + comprobador
              # feat/ficha_agente_ia: crear un agente desde la ficha en unos cuantos clics
              get :ficha_catalog, to: 'tracking_templates/fichas#catalog'
              post :ficha_preview, to: 'tracking_templates/fichas#preview'
              post :ficha_create, to: 'tracking_templates/fichas#create'
              post :ficha_suggest, to: 'tracking_templates/fichas#suggest'
              get 'ficha_sheet/:source_id', to: 'tracking_templates/fichas#sheet_preview'
              post 'ficha_sheet/:source_id/suggest', to: 'tracking_templates/fichas#sheet_suggest'
              post 'ficha_ticket/:case_type_id/suggest', to: 'tracking_templates/fichas#ticket_suggest'
              post 'ficha_questions/suggest', to: 'tracking_templates/fichas#questions_suggest'
              post 'ficha_variables/suggest', to: 'tracking_templates/fichas#variables_suggest'
              post :ficha_test, to: 'tracking_templates/fichas#run_test'
              get 'ficha_test/:turn_id', to: 'tracking_templates/fichas#test_result'
            end
            # feat/ficha_agente_ia: la ficha de un agente que ya existe y sus cambios contra el prompt
            resource :ficha, only: [:show, :update], module: :tracking_templates do
              post :apply
              post :activate
              post :test, action: :test_existing
            end
            # proyecto@ai_agent_attachments: archivos del Agente IA referenciados por {{name}}
            resources :attachments, only: [:index, :create, :update, :destroy], module: :tracking_templates
            # proyecto@publicar_prompts: publicar el prompt para que otras cuentas lo bajen
            resource :publication, only: [:show, :create, :destroy], module: :tracking_templates
            # feat/agentes_ia_unificado (rescate F4): historial, diff y restauración
            resources :versions, only: [:index, :show], module: :tracking_templates do
              member do
                post :restore
              end
            end
          end
          # @query_databases — conexiones a ERPs + consultas predefinidas + consola
          resources :external_db_connections, only: [:index, :show, :create, :update, :destroy] do
            member do
              post :test_connection
              post :seed_queries
            end
            resources :external_db_queries, only: [:index, :show, :create, :update, :destroy]
          end
          get  'external_db_console/catalog', to: 'external_db_console#catalog'
          post 'external_db_console/run',     to: 'external_db_console#run'
          post 'external_db_console/ask',     to: 'external_db_console#ask'
          post 'external_db_console/try_asked', to: 'external_db_console#try_asked' # proyecto@erp_productos
          resources :erp_collection_bots, only: [:index, :show, :create, :update, :destroy] do
            post :preview, on: :member
          end
          resources :contact_tracking_imports, only: [:create] # proyecto@import_seguimiento
          resources :contact_tracking_bulk_assigns, only: [:create, :update] do # proyecto@bulk_tracking_assign
            post :preview, on: :collection # @campanas_vendedor — dry-run de buckets
          end
          # @campanas_vendedor / @automatizacion_campanas (create = campaña continua)
          # feat/chat_interno (plan v2) — la bandeja «Interno»
          resource :brand, only: [:update, :destroy] # feat/apariencia B1: logo y color de la empresa
          resource :internal_channel, only: [:show] do
            post :directs
            get :unread
          end
          # Seguimiento IA — el agente nuevo con herramientas (Delegar a agente desde el caso y Dali)
          resources :ai_follow_ups, only: [:index, :create] do
            get :templates, on: :collection
            get :context, on: :collection
            get :inboxes, on: :collection
            get :running, on: :collection # quién le da seguimiento (IA o agente a medida)
            member do
              post :pause
              post :resume
              post :cancel
            end
          end
          # Plantillas de seguimiento: la receta de un Seguimiento IA para volver a usarla
          resources :email_signatures, only: [:index, :create, :update, :destroy] do # Catálogos › Firmas de correo
            post :preview, on: :collection
            post :duplicate, on: :member
          end
          resources :ai_follow_up_presets, only: [:index, :create, :update, :destroy]
          # Cobranza: la cartera por cortes (Excel/CSV y, después, los sistemas administrativos) y su agente
          resources :collections, only: [] do
            collection do
              get :overview
              get :template
              post :preview
              get :imports
              post :imports, action: :create_import
              get :customers
              post 'customers/create_pending', action: :create_pending
              get 'customers/:id', action: :customer
              post 'customers/:id/link', action: :link
              post 'customers/:id/create', action: :create_customer
              post 'customers/:id/ignore', action: :ignore
              get :promises
              get :claims
              post 'claims/:id/review', action: :review_claim
              post 'receivables/:id/pay', action: :pay
            end
          end
          # Campaña con Vendedor IA (Motor 2.0): pantalla nueva; pausar/reanudar son los de tracking_campaigns
          resources :motor2_campaigns, only: [:show, :create, :update] do
            collection do
              get :options
              post :preview
              post :preview_csv
              post :test
              post :test_email
              post :cases
              post :run_case
              post :offer_item, to: 'motor2_campaigns/offer_items#create' # Ofrecer: lo que no está en el Catálogo (No catalogado)
            end
            member do
              post :list
              get :check
              post :launch
              get :results
              get :contacts
              get :contacts_csv, to: 'motor2_campaigns/contacts_csvs#show' # «Descargar lista» de un grupo
              post :send_now
              post :insights
              post :follow_up
              post :duplicate
              post :simulate
              get :test_run
              post :test_run, action: :start_test_run
              delete :test_run, action: :stop_test_run
              post :copy, to: 'motor2_campaigns/copies#create' # «Redactar con Dali» (TrackingCampaigns::CopyWriter)
            end
            resources :files, only: [:index, :create, :update, :destroy], controller: 'motor2_campaigns/files' do
              post :read, on: :member # Ofrecer: «Leer el flyer con IA» (TrackingCampaigns::FlyerReader)
            end
          end
          resources :tracking_campaigns, only: [:index, :show, :create, :update, :destroy] do
            get :entries, on: :member # proyecto@automatizacion_campanas: inscritos y omitidos
            post :launch, on: :member, to: 'tracking_campaigns/launches#create' # proyecto@automatizacion_campanas: poner en curso una Guardada
            post :pause, on: :member, to: 'tracking_campaigns/pauses#create' # pausar a mano
            post :resume, on: :member, to: 'tracking_campaigns/resumes#create' # proyecto@automatizacion_campanas: reanudar pausada
            post :finish, on: :member, to: 'tracking_campaigns/finishes#create' # terminar a mano (conserva Resultados)
            post :hand_off, on: :member, to: 'tracking_campaigns/hand_offs#create' # prospeccion V6: entregar un interesado
            patch :handoff_settings, on: :member, to: 'tracking_campaigns/handoff_settings#update' # prospeccion P2: tablero, plazo y escalar
            post :subject_winner, on: :member, to: 'tracking_campaigns/subject_winners#create' # prospeccion P3: quedarse con un asunto
            patch :scoring, on: :member, to: 'tracking_campaigns/scorings#update' # prospeccion P4: pesos y reglas de la puntuación
          end
          namespace :contact_trackings do # proyecto@contact_tracking — dashboard
            resource :overview, only: [:show], controller: :overview
            get 'list', to: 'list#index' # listado filtrable a nivel cuenta
            # proyecto@asistente_agentes_ia — generador de Entrenamientos
            get  'assistant/inventory', to: 'assistant#inventory'
            post 'assistant/validate',  to: 'assistant#validate'
            post 'assistant/interview', to: 'assistant#interview'
            get  'assistant/interview/:turn_id', to: 'assistant#interview_result'
            post 'assistant/save',      to: 'assistant#save'
            get  'assistant/session',   to: 'assistant#resume'
            get  'assistant/sessions',      to: 'assistant#sessions'
            get  'assistant/sessions/previous', to: 'assistant#previous_session' # feat/ficha_agente_ia
            post 'assistant/sessions/:id/continue', to: 'assistant#continue_session' # feat/ficha_agente_ia
            get  'assistant/sessions/:id',  to: 'assistant#show_session'
            delete 'assistant/sessions/:id', to: 'assistant#discard_session'
            get  'assistant/sessions/:id/versions/:number', to: 'assistant#show_version'
            get  'assistant/progress/:turn_id', to: 'assistant#progress'
            post 'assistant/suggested_tests', to: 'assistant_tools#suggested_tests'
            post 'assistant/optimize', to: 'assistant_tools#optimize'
            get  'assistant/optimize/:turn_id', to: 'assistant_tools#optimize_result'
            post 'assistant/explain', to: 'assistant_tools#explain'
            post 'assistant/proofread', to: 'assistant_tools#proofread'
            post 'assistant/transcribe', to: 'assistant_tools#transcribe'
            post 'assistant/route_scope', to: 'assistant_tools#route_scope'
            # proyecto@publicar_prompts — la Galería: los prompts publicados solo se ven y se bajan aquí
            get  'assistant/published_prompts',     to: 'assistant_published_prompts#index'
            get  'assistant/published_prompts/:id', to: 'assistant_published_prompts#show'
            post 'assistant/published_prompts/:id/install', to: 'assistant_published_prompts#install'
            post 'assistant/published_prompts/:id/seen',    to: 'assistant_published_prompts#seen'
            get  'assistant/audit',     to: 'assistant#audit'
            post 'assistant/dry_run',   to: 'assistant#dry_run'
            # el encargo (.md) con la idea del agente — ver docs/importar_prompt_md_plan.md
            post 'assistant/briefs', to: 'assistant_briefs#create'
            post 'assistant/briefs/from_instructions', to: 'assistant_briefs#from_instructions'
            get  'assistant/briefs/:id',         to: 'assistant_briefs#show'
            get  'assistant/briefs/:id/content', to: 'assistant_briefs#content'
            post 'assistant/briefs/:id/digest',  to: 'assistant_briefs#digest'
            post 'assistant/briefs/:id/compose', to: 'assistant_briefs#compose'
            post 'assistant/briefs/:id/cover',   to: 'assistant_briefs#cover'
            post 'assistant/briefs/:id/knowledge', to: 'assistant_knowledge#suggestions'
            post 'assistant/briefs/:id/knowledge/create', to: 'assistant_knowledge#create'
            # «Probar el agente»: la pila de pruebas en vivo (docs/importar_prompt_extenso_plan.md, M5)
            post 'assistant/test_battery', to: 'assistant_test_battery#create'
            get  'assistant/test_battery/:id', to: 'assistant_test_battery#show'
            get  'assistant/test_battery/:id/report', to: 'assistant_test_battery#report'
            # proyecto@diagrama_agente_ia F3: la pila guardada de cada agente
            get    'assistant/test_cases',          to: 'assistant_test_cases#index'
            post   'assistant/test_cases',          to: 'assistant_test_cases#create'
            post   'assistant/test_cases/generate', to: 'assistant_test_cases#generate'
            post   'assistant/test_cases/run_dry',  to: 'assistant_test_cases#run_dry'
            post   'assistant/test_cases/run_live', to: 'assistant_test_cases#run_live'
            post   'assistant/test_cases/compare',  to: 'assistant_test_cases#compare'
            post   'assistant/test_cases/:id/dry',  to: 'assistant_test_cases#dry_one'
            patch  'assistant/test_cases/:id',      to: 'assistant_test_cases#update'
            delete 'assistant/test_cases/:id',      to: 'assistant_test_cases#destroy'
            # armar un agente desde cero conversando (llena las instrucciones iniciales)
            post 'assistant/drafting_chat', to: 'assistant_drafting#create'
            # proyecto@crear_agente_conversando F3: lo corregido a mano en Definición/Variables/Datos fijos
            patch 'assistant/drafting_chat/fields', to: 'assistant_drafting#fields'
            # F4: el .md de las instrucciones del agente, para otra IA
            post 'assistant/export', to: 'assistant_export#create'
            # §15: probar las fuentes del agente como las busca él
            post 'assistant/source_probe', to: 'assistant_source_probe#index'
            post 'assistant/source_probe/run', to: 'assistant_source_probe#run'
            put 'assistant/autosave', to: 'assistant_autosave#update'
            patch 'assistant/sessions/:id/name', to: 'assistant_autosave#rename'
            post 'assistant/conversation_review', to: 'assistant_review#create'
            # proyecto@adaptar_prompts_publicados — pestaña «Configurar»: qué falta y aplicarlo
            post 'assistant/adaptation', to: 'assistant_adaptation#index'
            post 'assistant/adaptation/apply', to: 'assistant_adaptation#apply'
            post 'assistant/adaptation/suggest_variables', to: 'assistant_adaptation#suggest_variables'
            post 'assistant/adaptation/mark_variables', to: 'assistant_adaptation#mark_variables'
            get  'assistant/conversation_review/:turn_id', to: 'assistant_review#show'
          end

          # @knowledge_sources
          get    'knowledge_base/items', to: 'knowledge_base#items'
          get    'knowledge_base/item_categories', to: 'knowledge_base#item_categories'
          get    'knowledge_base/sources',          to: 'knowledge_base#sources'
          post   'knowledge_base/sources',          to: 'knowledge_base#create_source'
          patch  'knowledge_base/sources/:id',      to: 'knowledge_base#update'
          delete 'knowledge_base/sources/:id',      to: 'knowledge_base#destroy'
          post   'knowledge_base/sources/:id/sync', to: 'knowledge_base#sync'
          patch  'knowledge_base/sources/:id/purpose', to: 'knowledge_base#purpose' # «¿Qué hay aquí?» (Motor2::SourceMap)
          post   'knowledge_base/search', to: 'knowledge_base#search'
          post   'knowledge_base/discourse_categories', to: 'knowledge_base#discourse_categories'
          get    'knowledge_base/search_settings',  to: 'knowledge_base#search_settings'
          patch  'knowledge_base/search_settings',  to: 'knowledge_base#update_search_settings'
          post   'knowledge_base/directive',        to: 'knowledge_base#directive'
          resources :automation_rules, only: [:index, :create, :show, :update, :destroy] do
            post :clone
          end
          resources :macros, only: [:index, :create, :show, :update, :destroy] do
            post :execute, on: :member
          end
          resources :sla_policies, only: [:index, :create, :show, :update, :destroy]

          # =========================================================================
          # @tickets_cases — Gestor de Tickets
          # =========================================================================
          # Asistente (Dali) — asistente conversacional de toda la plataforma
          # Buscar en todo (la lupa): contactos, organizaciones y casos
          get :global_search, to: 'global_search#index'
          resource :assistant, only: [:show], controller: 'assistant' do
            post :messages
            post :reset
            patch :settings
            post :transcribe
            post :mobile_link
            post :push_subscription
            post 'proposals/:id/confirm', action: :confirm
            post 'proposals/:id/cancel', action: :cancel
            post 'proposals/:id/undo', action: :undo # agente de soporte F21: deshacer un arreglo
          end
          resources :case_tickets, only: [:index, :show, :create, :update] do
            # Plan-Trabajo-Campo R1 — reporte de servicio de la orden de trabajo
            resource :service_report, only: [:show, :update], controller: 'case_service_reports' do
              post :logs, action: :create_log
              delete 'logs/:id', action: :destroy_log
              post :timer
              post :time_entries, action: :create_time_entry
              delete 'time_entries/:id', action: :destroy_time_entry
              patch 'time_entries/:id', action: :update_time_entry # F1.3: cómo se cobra (billing)
              post :deliver
              post :external_link # Plan-Trabajo-Campo R5 — técnico externo
              delete :external_link, action: :revoke_external_link
            end
            collection do
              get :metrics
              get :kb_portals
              post :bulk # @tickets_cases P3 — acciones en lote desde la cola
            end
            member do
              patch :transition
              patch :move # @tickets_cases — mover de columna en el Kanban por tipo
              patch :assign
              patch :escalate
              patch :change_approval
              post :generate_article
              post :apply_ai_suggestion # @tickets_cases 3B
              delete :dismiss_ai_suggestion # @tickets_cases 3B
              post :suggest_reply # @tickets_cases 3C
              post :summarize # @tickets_cases 3E
              post :detect_duplicates # @tickets_cases 3D
              post :follow_up # @tickets_cases 3F
              patch :lock   # @tickets_cases — bloqueo de ticket
              patch :unlock # @tickets_cases — bloqueo de ticket
              get :presence, action: :track_presence # K1 — quién más está en el caso (GET: quien solo ve también avisa)
              patch :reopen # @tickets_cases — reapertura de ticket cerrado
              patch :outcome  # Plan-Clase-Comercial F3 — cerrar oportunidad con resultado
              patch :postpone # Plan-Clase-Comercial F3
              patch :resume   # Plan-Clase-Comercial F3
              post :work_order # Plan-Clase-Orden-de-Trabajo F2b — crear orden desde este caso
              post :project # Plan-Clase-Proyecto P2 — crear proyecto desde una oportunidad ganada
              patch :assign_client # el caso interno pasa a ser de un cliente (organización y contacto)
            end
            resources :case_events, only: [:index]
            # @tickets_cases — ligar (o crear) la conversación de un caso que no tiene
            resource :case_conversation, only: [:create], path: 'conversation'
            # Plan Actividad del caso — conversaciones ligadas (principal y adicionales) y la actividad
            resources :case_conversations, only: [:index, :destroy], path: 'conversations' do
              get :move_targets, on: :collection # casos del mismo contacto a los que se puede mover
              member do
                post :move    # { target_case_id } — pasa la conversación a otro caso
                post :primary # la adicional pasa a ser la principal
              end
            end
            resource :case_activity, only: [:show], path: 'activity'
            # @tickets_cases 2E — relaciones entre tickets
            resources :case_ticket_relations, only: [:index, :create, :destroy], path: 'relations'
            # @tickets_cases — tareas/subtareas del ticket
            resources :case_tasks, only: [:index, :create, :update, :destroy], path: 'tasks' do
              post :cancel, on: :member # con motivo
              post :schedule, on: :member # pasarla a la agenda (Cases::Conversion)
              # Tareas con el cliente — lo que pasó en su portal; responder o regresarla
              resources :client_entries, only: [:index, :create], controller: 'case_task_client_entries' do
                post :return, on: :collection, action: :return_task
              end
            end
            # Plan-Clase-Orden-de-Trabajo F2a — materiales de la orden
            resources :case_work_order_items, only: [:create, :update, :destroy], path: 'work_order_items'
            # Plan-Servicio-Taller-Equipos — panel de taller, lecturas y refacciones pedidas
            resource :case_workshop, only: [:show], path: 'workshop' do
              post :reading
            end
            resources :part_orders, only: [:create, :update, :destroy]
            # Plan-Organizador-Sectores F1.4 — pedidos al proveedor de una venta
            resources :purchase_orders, only: [:index, :create, :update, :destroy]
            # Plan-Clase-Proyecto P2 — casos dentro del proyecto (crear o ligar / quitar)
            resources :case_project_children, only: [:index, :create, :destroy], path: 'project_children' do
              collection { get :timeline } # Plan-Clase-Proyecto P3 — línea de tiempo
            end
            # @tickets_cases — notas internas (viven en case_events, no en tabla propia)
            resources :case_notes, only: [:index, :create, :update, :destroy], path: 'notes'
            resource :investigation, only: [:show, :create], controller: 'case_investigations' # soporte F7
            resource :fault, only: [:show, :update], controller: 'case_faults' do # soporte: recuadro «Falla nuestra» (K5)
              post :notice, action: :send_notice
            end
            # @tickets_cases F1 — reuniones del ticket y sus series (plan §4.5)
            resources :case_meetings, only: [:index, :create, :update, :destroy], path: 'meetings' do
              collection do
                get :upcoming # @tickets_cases F5 — reuniones futuras que quedarían huérfanas
              end
              member do
                patch :hold   # marcar realizada / no asistió
                patch :cancel # scope: 'one' | 'all'
                post  :resync # reintentar el espejo con Google (F3)
                patch :align_task_due # @tickets_cases F6 — mover el vencimiento de la tarea
                post  :to_task # pasarla a tarea sin hora (Cases::Conversion)
              end
            end
            resources :case_meeting_series, only: [:create, :update, :destroy], path: 'meeting-series'
          end
          resources :case_rules, only: [:index, :create, :update, :destroy]
          # @tickets_cases — «Tienes avisos importantes» de Mi día (avisos sin leer con peso)
          resources :case_notices, only: [:index]
          # @tickets_cases — «Mi resumen» de la página Inicio
          resource :my_summary, only: [:show], controller: 'my_summary'
          # Academia Kontrolya — «Mi capacitación» (Inicio): módulos, ejercicios y Cliente de práctica
          resource :academy, only: [:show], controller: 'academy' do
            post 'steps/:module_key/:step_key/start', action: :start
            post 'steps/:module_key/:step_key/check', action: :check
            post 'steps/:module_key/:step_key/confirm', action: :confirm
            get 'steps/:module_key/:step_key/lesson', action: :lesson # solo sus secciones (2026-12-16)
            patch :goal, action: :goal # objetivo diario (2026-12-16)
            get :news, action: :news # Novedades (2026-12-16)
            post 'news/seen', action: :seen_all
            post 'steps/:module_key/:step_key/seen', action: :seen
            get 'guides/:key', action: :guide
            post :practice, action: :create_practice
            delete :practice, action: :destroy_practice
          end
          # @tickets_cases — Bandeja de tareas: índice a nivel cuenta (no anidado bajo un ticket)
          resources :task_reports, only: [:index, :create] do # Reporte de cierre
            get :suggestion, on: :collection
          end
          resources :agenda_visits, only: [:show] do # Visitas sin orden de trabajo
            get :arrivals, on: :collection
            post :on_my_way, on: :member
            post :arrive, on: :member
          end
          # Presupuesto de ventas — metas por vendedor y vendedor + cliente, y su avance.
          resources :sales_budgets, only: [:index] do
            collection do
              put :bulk
              post :copy
              delete :client
              get :report
            end
          end
          resources :task_outcomes, only: [:index, :create, :update, :destroy] do
            patch :settings, on: :collection
          end
          # Plan-Agenda — tareas sin caso de la captura rápida (solo en Kontrolya).
          resources :quick_tasks, only: [:create, :update, :destroy] do
            post :cancel, on: :member # con motivo
            post :schedule, on: :member # pasarla a la agenda
            post :link_case, on: :member # ligarla a un caso abierto (2026-12-08)
          end
          # Plan-Agenda — lo agendado desde el calendario: con caso o solo con su contacto.
          resources :task_recurrences, only: [:index, :create, :update, :destroy] # Tareas que se repiten
          resources :agenda_items, only: [:index, :show, :create, :update, :destroy] do
            get :cases, on: :collection
            get :tasks, on: :collection # tareas pendientes para «Reportar avance»
            post :to_task, on: :member # pasarla a tarea sin hora
            post :decline, on: :member # participante: «No puedo ir»
            get :busy, on: :collection # ¿los participantes ya tienen algo a esa hora?
          end
          resources :case_tasks, only: [:index], controller: 'case_tasks_index' do
            put :my_day_plan, on: :collection # Plan-Bandeja-Prioridad F2 — orden propio de «Mi día»
            post :my_day_ai, on: :collection  # Plan-Bandeja-Prioridad F4 — «Plan de mi día» con IA
            get :client_pending, on: :collection # «Pendientes» del contacto y de la organización
          end
          # Tareas con el cliente — «Esperando al cliente» en Mi día y «Recordarle»
          get 'case_tasks/client_watch', to: 'client_task_watches#index'
          post 'case_tasks/:id/remind_client', to: 'client_task_watches#remind'
          get 'case_tasks/:id/history', to: 'task_histories#show', as: :case_task_history # historial de la tarea
          # «Cómo habla tu empresa»: base común de Seguimiento IA y Agentes listos
          resource :ai_voice, only: [:show, :update], controller: 'ai_voice' do
            post :preview
            post :format_suggest
          end
          # Agentes listos: puestos empaquetados que la empresa activa en sus bandejas
          resources :ready_agents, only: [:index, :create, :update, :destroy] do
            post :test, on: :collection # chat de prueba (no guarda ni manda nada)
            post :matrix, on: :collection # «Atención a clientes»: probar los ejemplos sí/no de las áreas
            get :metrics, on: :member # «Atención a prospectos»: cómo terminan, dónde se van y de qué anuncio vienen
            post :suggest, on: :collection # ejemplos por área o preguntas para calificar, según «Tu negocio»
          end
          # Ajustes › Tu empresa: sector y capacidades (Plan-Organizador-Sectores)
          resource :business_profile, only: [:show, :update] do
            post :start_trial # Módulos: probar un módulo (Kontrolya::Modules)
            post :toggle_module # prenderlo o apagarlo (con licencia)
            post :redeem_code # activarlo con el código de Kontrolya
          end
          # Venta en ruta y reparto (capacidad :route_sales)
          resource :fleet, only: [], controller: 'fleet' do
            get '/', action: :index
            post :trucks, action: :create_truck
            patch 'trucks/:id', action: :update_truck
            post 'assets/:id/delivery', action: :set_delivery
            post :drivers, action: :create_driver
            post 'drivers/:id/reset_link', action: :reset_link
          end
          resources :sales_routes, only: [:index, :create, :update, :destroy]
          resource :route_day, only: [:show], controller: 'route_day' do
            post :visits, action: :add_visit
            post 'visits/:id/no_sale', action: :no_sale
            post :orders, action: :order
            get :catalog
          end
          resources :route_orders, only: [:index] do
            post :cancel, on: :member
          end
          resources :delivery_runs, only: [:index, :create, :show] do
            member do
              patch 'stops/:stop_id', action: :update_stop
              post :send_link
              post :settle
            end
          end
          resource :route_sales_report, only: [:show]
          # Ventas › Control de viáticos (capacidad :travel_expenses)
          resources :travel_expenses, only: [:index, :create, :update, :destroy] do
            collection do
              post :review
              post :reimburse
              get :people
              get :balances
              get :report
              post :advances
              post 'advances/:id/settle', action: :settle, as: :settle_advance
            end
          end
          # Plan-Organizador-Sectores F2 — calendario de obligaciones y documentos que manda el cliente
          resources :obligations, only: [:update] do
            collection do
              get :types
              post :types, action: :create_type
              patch 'types/:id', action: :update_type
              delete 'types/:id', action: :destroy_type
              post :presets, action: :add_presets
              get :assignments
              post :assignments, action: :create_assignments
              patch 'assignments/:id', action: :update_assignment
              delete 'assignments/:id', action: :destroy_assignment
              get :board
            end
          end
          # Expediente del cliente (2026-12-10): pestaña «Archivos» del caso, la organización y el contacto
          resources :client_files, only: [:index, :create, :update, :destroy] do
            collection do
              post :from_message
              post :link # 2026-12-11: «Agregar liga» / «Elegir de Drive»
            end
          end
          # 2026-12-11: Google Drive de la empresa y almacenamiento de la cuenta (Ajustes › Tu empresa)
          resource :drive_connection, only: [:show, :create, :destroy] do
            get :picker_token
          end
          resource :storage, only: [:show, :update], controller: 'storage'
          # Tablero de control (Plan-Informes-BI, 2026-12-11): Informes › Tableros de control y Constructor › Tableros
          resources :control_boards, only: [:index, :show, :create, :update, :destroy] do
            get :export, on: :member
            patch :layout, on: :member
          end
          resources :control_board_indicators, only: [:show, :create, :update, :destroy] do
            collection do
              get :metrics
              post :preview
              post :suggest_goal
              post :reorder
            end
          end
          resource :control_board_builder, only: [:show], controller: 'control_board_builder' do
            post :messages
            patch :draft
            post :save
            post :reset
          end
          resources :bi_interventions, only: [:index] do
            member do
              post :approve
              post :reject
            end
          end
          resources :bi_requests, only: [:index, :update]
          resources :document_requests, only: [:index, :create, :update, :destroy] do
            collection do
              get :status
              post :ask
            end
          end
          # Plan-Organizador-Sectores F2 — pagos del cliente (con comprobante) y rentabilidad por cliente
          resources :client_payments, only: [:index, :create, :update, :destroy] do
            member do
              post :confirm
              post :return, action: :return_payment
            end
          end
          # Vencimientos del cliente (e.firma, CSD…): va con Obligaciones
          resources :client_deadlines, only: [:index, :create, :update, :destroy]
          resources :profitability, only: [:index] do
            patch :settings, on: :collection
          end
          # Ventas › Horas por cobrar (Plan-Organizador-Sectores F1.3)
          resources :billable_hours, only: [:index] do
            collection do
              post :quote
              patch :settings
            end
          end
          # Informes › Calificaciones (Plan-Organizador-Sectores F1.5)
          resources :case_ratings, only: [:index]
          # Ajustes › Demostraciones: exportar / importar kits de demo (agentes, catálogo, bandejas) y limpiarlos
          resources :demo_kits, only: [:index, :destroy] do
            collection do
              post :export
              post :preview
              post :import
            end
            post :clean, on: :member
          end
          resources :ready_agent_sessions, only: [:index] do
            post :take, on: :collection # «La atiendo yo» (2026-12-18)
            member do
              patch :pause
              patch :resume
              patch :cancel_follow_up # «no le escribas más»: alguien del equipo lo va a atender
            end
          end
          resources :case_types, only: [:index, :create, :update, :destroy] do
            post :change_class, on: :member # cambiar de clase: tipo nuevo + retirar el de antes
            resources :case_type_fields, only: [:index, :create, :update, :destroy], path: 'fields' # @tickets_cases 2K
            # @tickets_cases — columnas del Kanban por tipo (Opción A+)
            resources :case_type_columns, only: [:index, :create, :update, :destroy], path: 'columns' do
              put :replace, on: :collection
              # Plan-Plantilla-Tareas-Etapa — tareas plantilla de la etapa
              resources :case_type_column_tasks, only: [:index, :create, :update, :destroy], path: 'tasks' do
                put :reorder, on: :collection
              end
            end
          end
          resources :case_services, only: [:index, :create, :update, :destroy] # @tickets_cases 2B
          resources :case_categories, only: [:index, :create, :update, :destroy] # @tickets_cases 2B
          resources :case_sla_policies, only: [:index, :create, :update, :destroy] # @tickets_cases 2I
          resources :case_portals, only: [:index, :create, :update, :destroy] # @tickets_cases — User Portal
          resource  :case_setting, only: [:show, :update] # @tickets_cases — modo simple/ITIL
          # Reglas de uso (N-REGLAS) — Mi resumen › Reglas de uso: cumplimiento y lo que hay que corregir.
          get 'usage_rules_audit', to: 'usage_rules_audits#show'
          get 'usage_rules_audit/items', to: 'usage_rules_audits#items'
          resources :case_outcome_reasons, only: [:index, :create, :update, :destroy] # Plan-Clase-Comercial F3
          resource  :case_folio_config, only: [:show, :update], controller: 'case_folio_configs'
          resource  :case_ai_config, only: [:show, :update], controller: 'case_ai_configs' # @tickets_cases 3A
          # =========================================================================
          resources :custom_roles, only: [:index, :create, :show, :update, :destroy]
          resources :campaigns, only: [:index, :create, :show, :update, :destroy]
          resources :dashboard_apps, only: [:index, :show, :create, :update, :destroy]
          namespace :channels do
            resource :twilio_channel, only: [:create]
          end
          # proyecto@waba_chatwoot
          namespace :whatsapp do
            resource :authorization, only: [:create]
            # diag/waba F1 — pestaña «Diagnóstico» de la bandeja (id = inbox_id)
            resources :health_checks, only: [:show] do
              member do
                post :run
                post :subscribe
              end
            end
            # @waba_templates — gestión de plantillas (crear/submit/editar/borrar en Meta).
            resources :templates, only: [:index, :show, :create, :update, :destroy] do
              collection do
                post :sync
                post :import
                # feat/plantillas_whatsapp_mejoras F6: subir el archivo de muestra del encabezado
                post :header_samples
                post :ai_draft # «Crear con IA»: borrador con lo que quiere lograr
              end
              # feat/plantillas_whatsapp_mejoras: dónde se usa, antes de borrarla
              get :usage, on: :member
            end
          end

          # KANBAN0725
          namespace :conversations do
            resources :kanban, only: [] do
              collection do
                get :filter_by_kanban_type
                get :filter_by_kanban_process
                get :filter_by_both_kanban
              end
            end
          end
          # KANBAN0725

          resources :conversations, only: [:index, :create, :show, :update] do
            collection do
              get :meta
              get :search
              post :filter
              post :search_by_contacts # proyecto@search_by_contacts - Search conversations by phone numbers and/or emails
              # KANBAN0725
              get :available_kanban_types
              # KANBAN0725
            end
            scope module: :conversations do
              resources :messages, only: [:index, :create, :destroy] do
                member do
                  post :translate
                  post :forward
                  post :retry
                end
              end
              resources :assignments, only: [:create]
              resources :labels, only: [:create, :index]
              resource :participants, only: [:show, :create, :update, :destroy]
              resource :direct_uploads, only: [:create]
              resource :draft_messages, only: [:show, :update, :destroy]
              # Los casos ligados a la conversación (panel: «Mover a otro caso» y «Desligar del caso»)
              resources :case_links, only: [:index]
            end
            member do
              post :mute
              post :unmute
              post :transcript
              post :toggle_status
              post :toggle_priority
              post :toggle_typing_status
              post :update_last_seen
              post :unread
              post :custom_attributes
              get :attachments
              # KANBAN0725
              patch :assign_kanban_type
              patch :update_kanban_process
              patch :update_kanban_process_only
              patch :bulk_update_kanban
              # KANBAN0725
            end
          end

          resources :search, only: [:index] do
            collection do
              get :conversations
              get :messages
              get :contacts
            end
          end

          resources :contacts, only: [:index, :show, :update, :create, :destroy] do
            collection do
              get :active
              get :search
              post :filter
              post :import
              post :export
            end
            member do
              get :contactable_inboxes
              post :destroy_custom_attributes
              delete :avatar
            end
            scope module: :contacts do
              resources :conversations, only: [:index]
              resources :contact_inboxes, only: [:create]
              resource :owner, only: [:show, :update] # Responsable fijo del contacto
              resources :organization_links, only: [:create, :update, :destroy] # También trabaja con (2026-12-09)
              resource :summary, only: [:show] # Página del contacto › Resumen
              resource :opt_out, only: [:create, :destroy] # prospeccion V4: marcar / quitar «no contactar»
              resource :prospect_score, only: [:show] # prospeccion P4 (D19): su puntuación más reciente
              resources :labels, only: [:create, :index]
              resources :notes
            end

            # =========================================================================
            # 🤖 SEGUIMIENTOS AUTOMÁTICOS CON IA - Contact Trackings
            # proyecto@contact_tracking v2.0
            # =========================================================================
            # Sistema de seguimientos programables con integración de IA para:
            # - Generación de mensajes contextuales con OpenAI (GPT-4o-mini)
            # - Soporte nativo para WhatsApp Cloud API con plantillas HSM
            # - Múltiples intentos automáticos con intervalos configurables
            # - Análisis de intención para reprogramación inteligente
            # - Estados del ciclo de vida completo del seguimiento
            #
            # Estados disponibles:
            # - pending: Creado, esperando ejecución
            # - scheduled: Programado en cola de Sidekiq
            # - active: En proceso de ejecución
            # - paused: Pausado manualmente por el agente
            # - completed: Finalizado exitosamente
            # - cancelled: Cancelado por el agente
            # - failed: Falló en la ejecución
            #
            # Endpoints disponibles:
            # -------------------------------------------------------------------------
            # GET    /api/v1/accounts/:account_id/contacts/:contact_id/contact_trackings
            #        Lista todos los seguimientos del contacto
            #        Params opcionales: ?conversation_id=X&status=pending&inbox_id=Y
            #
            # POST   /api/v1/accounts/:account_id/contacts/:contact_id/contact_trackings
            #        Crea un nuevo seguimiento
            #        Body: { contact_tracking: { objective, scheduled_for, ... } }
            #
            # PATCH  /api/v1/accounts/:account_id/contacts/:contact_id/contact_trackings/:id
            #        Actualiza un seguimiento existente
            #
            # DELETE /api/v1/accounts/:account_id/contacts/:contact_id/contact_trackings/:id
            #        Elimina permanentemente un seguimiento
            #
            # POST   /api/v1/accounts/:account_id/contacts/:contact_id/contact_trackings/:id/pause
            #        Pausa temporalmente la ejecución
            #        Útil cuando el cliente solicita espera o no está disponible
            #
            # POST   /api/v1/accounts/:account_id/contacts/:contact_id/contact_trackings/:id/resume
            #        Reanuda un seguimiento pausado
            #        Continúa con los intentos restantes
            #
            # POST   /api/v1/accounts/:account_id/contacts/:contact_id/contact_trackings/:id/cancel
            #        Cancela definitivamente el seguimiento
            #        Acción irreversible, usar cuando el seguimiento ya no aplica
            #
            # Integración con servicios:
            # -------------------------------------------------------------------------
            # - OpenAI API: Generación de mensajes personalizados (AiFollowupService)
            # - WhatsApp Cloud API: Envío de mensajes y plantillas (WhatsappCloudService)
            # - Sidekiq: Ejecución programada de seguimientos (ContactTrackingJob)
            # - Sidekiq Cron: Jobs periódicos (ExecutePendingJob, CleanupJob)
            #
            # Componentes frontend:
            # -------------------------------------------------------------------------
            # - ContactTrackingModal.vue: Modal de gestión en panel de contacto
            # - Store Vuex: contactTrackings (state management)
            # - API Client: contactTrackings.js (comunicación con backend)
            # - Filtrado automático por conversación e inbox actual
            #
            # Jobs automáticos (Sidekiq):
            # -------------------------------------------------------------------------
            # - ContactTrackingJob: Ejecuta seguimientos individuales
            # - ExecutePendingJob: Busca y programa seguimientos pendientes (cada 5 min)
            # - CleanupJob: Limpia seguimientos completados antiguos (diario a las 3 AM)
            #
            # Ejemplo de uso (crear seguimiento):
            # -------------------------------------------------------------------------
            # POST /api/v1/accounts/1/contacts/123/contact_trackings
            # Authorization: Bearer YOUR_ACCESS_TOKEN
            # Content-Type: application/json
            #
            # {
            #   "contact_tracking": {
            #     "objective": "Seguimiento cotización plan premium",
            #     "scheduled_for": "2025-11-10T09:00:00Z",
            #     "max_attempts": 3,
            #     "interval_days": 2,
            #     "inbox_id": 1,
            #     "conversation_id": 456,
            #     "ai_context": "Cliente interesado en plan premium, presupuesto $5K, evaluando opciones"
            #   }
            # }
            #
            # Respuesta exitosa:
            # {
            #   "id": 1,
            #   "contact_id": 123,
            #   "conversation_id": 456,
            #   "inbox_id": 1,
            #   "objective": "Seguimiento cotización plan premium",
            #   "scheduled_for": "2025-11-10T09:00:00Z",
            #   "max_attempts": 3,
            #   "attempt_count": 0,
            #   "interval_days": 2,
            #   "ai_context": "Cliente interesado en plan premium, presupuesto $5K",
            #   "status": "pending",
            #   "last_attempt_at": null,
            #   "last_message_sent": null,
            #   "created_at": "2025-01-07T10:00:00Z",
            #   "updated_at": "2025-01-07T10:00:00Z"
            # }
            #
            # Documentación completa:
            # -------------------------------------------------------------------------
            # Backend: outputs/README.md
            # Frontend: outputs/FRONTEND_README.md
            # Instalación: outputs/INSTALACION_BACKEND_RAPIDA.md
            # Prompts IA: outputs/prompt_completo_y_optimizado_para_integrar_OpenAI.md
            # =========================================================================
            resources :contact_trackings, only: [:index, :show, :create, :update, :destroy] do
              collection do
                post :improve_text # Mejorar texto con IA
              end
              member do
                post :pause   # Pausar temporalmente el seguimiento
                post :resume  # Reanudar seguimiento pausado
                post :cancel  # Cancelar definitivamente el seguimiento
              end
            end
            # =========================================================================
            # FIN: proyecto@contact_tracking v2.0
            # =========================================================================
            # =========================================================================
            # 📅 SEGUIMIENTOS AUTOMÁTICOS V2.00 - Contact Schedules
            # #SEGUIMIENTOS_V2.00
            # =========================================================================
          end
          resources :csat_survey_responses, only: [:index] do
            collection do
              get :metrics
              get :download
            end
          end
          resources :applied_slas, only: [:index] do
            collection do
              get :metrics
              get :download
            end
          end
          resources :custom_attribute_definitions, only: [:index, :show, :create, :update, :destroy]
          resources :custom_filters, only: [:index, :show, :create, :update, :destroy]
          resources :inboxes, only: [:index, :show, :create, :update, :destroy] do
            get :assignable_agents, on: :member
            get :campaigns, on: :member
            get :response_sources, on: :member
            get :agent_bot, on: :member
            post :set_agent_bot, on: :member
            delete :avatar, on: :member
            # diag/llamadas_whatsapp (F6): la pestaña «Llamadas»
            resource :whatsapp_call_settings, only: [:show, :update], module: :inboxes
            resource :escalation_settings, only: [:show, :update], module: :inboxes # escalamiento (2026-12-08)
            # Dali Soporte por canales (docs/dali_soporte_canales_plan.md C4)
            resource :dali_support, only: [:show, :update], module: :inboxes, controller: 'dali_support' do
              delete 'links/:link_id', action: :unlink
            end
            resource :campaign_rules, only: [:show, :update], module: :inboxes # reglas de envío de campañas (2026-12-15)
            # feat/plantillas_whatsapp_mejoras: el archivo de una plantilla en la conversación (guardado o subido)
            resource :whatsapp_template_header, only: [:show, :create], module: :inboxes
          end
          resources :inbox_members, only: [:create, :show], param: :inbox_id do
            collection do
              delete :destroy
              patch :update
            end
          end
          resources :labels, only: [:index, :show, :create, :update, :destroy]
          resources :response_sources, only: [:create] do
            collection do
              post :parse
            end
            member do
              post :add_document
              post :remove_document
            end
          end

          resources :notifications, only: [:index, :update, :destroy] do
            collection do
              post :read_all
              get :unread_count
              post :destroy_all
            end
            member do
              post :snooze
              post :unread
            end
          end
          resource :notification_settings, only: [:show, :update]

          resources :teams do
            resources :team_members, only: [:index, :create] do
              collection do
                delete :destroy
                patch :update
              end
            end
          end

          namespace :twitter do
            resource :authorization, only: [:create]
          end

          namespace :tiktok do
            resource :authorization, only: [:create]
          end

          namespace :microsoft do
            resource :authorization, only: [:create]
          end

          namespace :google do
            resource :authorization, only: [:create]
          end

          namespace :instagram do
            resource :authorization, only: [:create]
          end

          namespace :google_calendar do
            resource :authorization, only: [:create, :destroy]
            resources :events, only: [:index, :create, :update, :destroy]
            # fix/calendario_google — calendario de compañeros visto con la conexión de quien mira.
            resources :coworkers, only: [:index] do
              collection do
                get :events
              end
            end
            resource :calendars, only: [:show, :update], controller: 'calendars' do
              collection do
                post :subscribe
                post :create_calendar
                post :update_calendar
              end
            end
            resource :availability, only: [:show], controller: 'availability'
            resource :sharing, only: [:create], controller: 'sharing'
            # fix/calendario_google F3c — «Compartir mi calendario» (reglas de acceso de Google).
            resources :sharing_rules, only: [:index, :update] do
              collection do
                put :share_email
              end
            end
          end

          resources :webhooks, only: [:index, :create, :update, :destroy]
          namespace :integrations do
            resources :apps, only: [:index, :show]
            resource :captain, controller: 'captain', only: [] do
              collection do
                get :sso_url
              end
            end
            resources :hooks, only: [:show, :create, :update, :destroy] do
              member do
                post :process_event
              end
            end
            resource :slack, only: [:create, :update, :destroy], controller: 'slack' do
              member do
                get :list_all_channels
              end
            end
            resource :dyte, controller: 'dyte', only: [] do
              collection do
                post :create_a_meeting
                post :add_participant_to_meeting
              end
            end
            resource :linear, controller: 'linear', only: [] do
              collection do
                get :teams
                get :team_entities
                post :create_issue
                post :link_issue
                post :unlink_issue
                get :search_issue
                get :linked_issues
              end
            end
            # CrmZeus E1 — prueba de conexión desde el servidor
            resource :crmzeus, controller: 'crmzeus', only: [] do
              collection do
                post :test_connection
              end
            end
            # CrmZeus E5 — CRMZeus avisa que cambió un cliente ligado
            post 'crmzeus/customers', to: 'crmzeus_customers#create'
            # CrmZeus S0.1 — «Sistema administrativo (ERP)»: la conexión con el ERP de la cuenta
            resource :erp, controller: 'erp', only: [:show, :update, :destroy] do
              post :test
            end
          end

          # KANBAN0725
          resources :kanban_type_processes, path: 'kanban_processes' do
            resources :kanban_processes, path: 'kanban_type_processes' do
              collection do
                patch :bulk_reorder
              end
            end
          end
          # KANBAN0725

          resources :working_hours, only: [:update]

          resources :portals do
            member do
              patch :archive
              put :add_members
              delete :logo
            end
            resources :categories
            resources :articles do
              post :reorder, on: :collection
            end
            resources :comments, controller: 'portal_comments', only: [:index, :update] # Centro de ayuda · Comunidad (F2)
            resources :article_feedbacks, only: [:index] # Centro de ayuda · Comunidad (F3)
            resources :chat_questions, controller: 'portal_chat_questions', only: [:index, :update] # Comunidad (F6)
            resources :chats, controller: 'portal_chats', only: [:index, :show] # Soporte eficiente E3
            resources :support_solutions, controller: 'portal_support_solutions', only: [:index, :update] # Agente de soporte F12
            resource :support_report, controller: 'portal_support_reports', only: [:show] # Soporte eficiente F3
            # Artículos traídos del foro (docs/foro_a_centro_ayuda_plan.md F0)
            resource :forum, controller: 'portal_forums', only: [:show, :update] do
              post :test
              post :run
            end
          end

          resources :upload, only: [:create]
        end
      end
      # end of account scoped api routes
      # ----------------------------------

      namespace :integrations do
        resources :webhooks, only: [:create]
      end

      resource :profile, only: [:show, :update] do
        delete :avatar, on: :collection
        member do
          post :availability
          post :auto_offline
          put :set_active_account
          post :resend_confirmation
        end
      end

      resource :notification_subscriptions, only: [:create, :destroy]

      namespace :widget do
        resource :direct_uploads, only: [:create]
        resource :config, only: [:create]
        resources :campaigns, only: [:index]
        resources :events, only: [:create]
        resources :messages, only: [:index, :create, :update]
        resources :conversations, only: [:index, :create] do
          collection do
            post :destroy_custom_attributes
            post :set_custom_attributes
            post :update_last_seen
            post :toggle_typing
            post :transcript
            get  :toggle_status
          end
        end
        resource :contact, only: [:show, :update] do
          collection do
            post :destroy_custom_attributes
            patch :set_user
          end
        end
        resources :inbox_members, only: [:index]
        resources :labels, only: [:create, :destroy]
        namespace :integrations do
          resource :dyte, controller: 'dyte', only: [] do
            collection do
              post :add_participant_to_meeting
            end
          end
        end
      end
    end

    namespace :v2 do
      resources :accounts, only: [:create] do
        scope module: :accounts do
          resources :summary_reports, only: [] do
            collection do
              get :agent
              get :team
            end
          end
          resources :reports, only: [:index] do
            collection do
              get :summary
              get :bot_summary
              get :agents
              get :inboxes
              get :labels
              get :teams
              get :conversations
              get :conversation_traffic
              get :bot_metrics
            end
          end
          # proyecto@metricas_casos — Informes de Casos (seguimiento de oportunidades)
          resources :case_reports, only: [] do
            collection do
              get :funnel
              get :outcome
              get :timeseries
              get :assignees
              get :velocity
              get :stalled
              get :pipeline # Plan-Clase-Comercial F5
              get :pipeline_committed # «Comprometidas»: por la fecha que prometió el cliente
              get :pipeline_stale   # Plan-Metricas-Comercial M2 — estancadas (a pedido)
              get :pipeline_monthly # Plan-Metricas-Comercial M3 — mes a mes (a pedido)
              get :work_orders # Plan-Clase-Orden-de-Trabajo F3
              get :projects # Plan-Clase-Proyecto P3
              get :business_summary # «Resumen del negocio» (admin + autorizados)
              post :business_summary_ai # «Explícame la semana»
              post :business_summary_conversations_ai # análisis de conversaciones (IA, a pedido)
            end
          end
        end
      end
    end
  end

  if ChatwootApp.enterprise?
    namespace :enterprise, defaults: { format: 'json' } do
      namespace :api do
        namespace :v1 do
          resources :accounts do
            member do
              post :checkout
              post :subscription
              get :limits
            end
          end
        end
      end

      post 'webhooks/stripe', to: 'webhooks/stripe#process_payload'
    end
  end

  # ----------------------------------------------------------------------
  # Routes for platform APIs
  namespace :platform, defaults: { format: 'json' } do
    namespace :api do
      namespace :v1 do
        resources :users, only: [:create, :show, :update, :destroy] do
          member do
            get :login
          end
        end
        resources :agent_bots, only: [:index, :create, :show, :update, :destroy] do
          delete :avatar, on: :member
        end
        resources :accounts, only: [:create, :show, :update, :destroy] do
          resources :account_users, only: [:index, :create] do
            collection do
              delete :destroy
            end
          end
        end
      end
    end
  end

  # ----------------------------------------------------------------------
  # Routes for inbox APIs Exposed to contacts
  namespace :public, defaults: { format: 'json' } do
    namespace :api do
      namespace :v1 do
        resources :inboxes do
          scope module: :inboxes do
            resources :contacts, only: [:create, :show, :update] do
              resources :conversations, only: [:index, :create, :show] do
                member do
                  post :toggle_status
                  post :toggle_typing
                  post :update_last_seen
                end

                resources :messages, only: [:index, :create, :update]
              end
            end
          end
        end

        resources :csat_survey, only: [:show, :update]
      end
    end
  end

  get 'hc/:slug', to: 'public/api/v1/portals#show'
  get 'hc/:slug/sitemap.xml', to: 'public/api/v1/portals#sitemap'
  get 'hc/:slug/chat', to: 'public/api/v1/portals/chats#show' # Centro de ayuda · Comunidad (F5): antes de :locale
  get 'hc/:slug/:locale', to: 'public/api/v1/portals#show'
  get 'hc/:slug/:locale/articles', to: 'public/api/v1/portals/articles#index'
  get 'hc/:slug/:locale/categories', to: 'public/api/v1/portals/categories#index'
  get 'hc/:slug/:locale/categories/:category_slug', to: 'public/api/v1/portals/categories#show'
  get 'hc/:slug/:locale/categories/:category_slug/articles', to: 'public/api/v1/portals/articles#index'
  get 'hc/:slug/articles/:article_slug', to: 'public/api/v1/portals/articles#show'
  # Centro de ayuda · Comunidad (F1): comentarios por artículo e identidad por correo en portales de clientes.
  get 'hc/:slug/articles/:article_slug/comments', to: 'public/api/v1/portals/comments#index'
  post 'hc/:slug/articles/:article_slug/comments', to: 'public/api/v1/portals/comments#create'
  post 'hc/:slug/articles/:article_slug/comments/:id/vote', to: 'public/api/v1/portals/community_votes#vote'
  post 'hc/:slug/articles/:article_slug/feedback', to: 'public/api/v1/portals/community_votes#feedback'
  post 'hc/:slug/community/code', to: 'public/api/v1/portals/community_identities#code'
  post 'hc/:slug/community/verify', to: 'public/api/v1/portals/community_identities#verify'
  delete 'hc/:slug/community/identity', to: 'public/api/v1/portals/community_identities#destroy'
  post 'hc/:slug/chat/messages', to: 'public/api/v1/portals/chats#create'
  post 'hc/:slug/chat/messages/:id/rating', to: 'public/api/v1/portals/chats#rate'
  post 'hc/:slug/chat/messages/:id/retry', to: 'public/api/v1/portals/chats#try_again' # con 👎, otra respuesta
  post 'hc/:slug/chat/messages/:id/fixes/:fix_id/confirm', to: 'public/api/v1/portals/chat_fixes#confirm' # soporte F23
  post 'hc/:slug/chat/messages/:id/fixes/:fix_id/undo', to: 'public/api/v1/portals/chat_fixes#undo' # soporte F23
  post 'hc/:slug/chat/messages/:id/channel_test/start', to: 'public/api/v1/portals/chat_channel_tests#start'
  post 'hc/:slug/chat/messages/:id/channel_test/check', to: 'public/api/v1/portals/chat_channel_tests#check'
  post 'hc/:slug/chat/messages/:id/channel_test/cancel', to: 'public/api/v1/portals/chat_channel_tests#cancel'
  # Historial de quien pregunta (docs/soporte_eficiente_plan.md E2)
  get 'hc/:slug/chat/history', to: 'public/api/v1/portals/chat_histories#index'
  patch 'hc/:slug/chat/history/:id', to: 'public/api/v1/portals/chat_histories#update'
  delete 'hc/:slug/chat/history/:id', to: 'public/api/v1/portals/chat_histories#destroy'
  # Dali Soporte por canales (docs/dali_soporte_canales_plan.md C1)
  get 'hc/:slug/chat/channels', to: 'public/api/v1/portals/chat_channels#index'
  post 'hc/:slug/chat/channels/code', to: 'public/api/v1/portals/chat_channels#code'
  delete 'hc/:slug/chat/channels/:id', to: 'public/api/v1/portals/chat_channels#destroy'
  post 'hc/:slug/chat/connection_lost', to: 'public/api/v1/portals/chat_connections#create' # docs/dali_registros_plan.md L1
  post 'hc/:slug/chat/company', to: 'public/api/v1/portals/chat_companies#update' # cambiar de empresa
  post 'hc/:slug/chat/restart', to: 'public/api/v1/portals/chats#restart' # «Nueva conversación»

  # ----------------------------------------------------------------------
  # @tickets_cases — User Portal (P1): superficie pública del cliente (estilo osTicket).
  # Se resuelve por slug (/portal/:slug). HTML server-rendered.
  get  'portal/:slug', to: 'public/case_portal#show', as: :case_portal
  # Plan-Catalogo-Cotizaciones V1 — la cotización que ve el cliente (enlace sin usuario).
  get  'cotizacion/:token',          to: 'public/quotes#show', as: :public_quote
  get  'reporte/:token',             to: 'public/service_reports#show', as: :public_service_report # Plan-Trabajo-Campo R1
  get  'cotizacion/:token/pdf',      to: 'public/quotes#pdf', as: :public_quote_pdf # Cotizaciones › Formatos
  post 'cotizacion/:token/aceptar',  to: 'public/quotes#accept', as: :public_quote_accept
  # CrmZeus Q4.1 — la cotización de CrmZeus que ve el cliente por su enlace (solo ver e imprimir).
  get  'cotizacion-crm/:token',      to: 'public/crm_quotes#show', as: :public_crm_quote
  post 'cotizacion/:token/rechazar', to: 'public/quotes#reject', as: :public_quote_reject
  # prospeccion V4 — baja desde el enlace de un correo del Agente IA (GET confirma, POST da de baja)
  get  'baja/:token', to: 'public/opt_outs#show', as: :public_opt_out
  post 'baja/:token', to: 'public/opt_outs#create'
  # Campaña con Vendedor IA — clic en una liga de un correo de campaña (TrackingCampaigns::ClickLink)
  get 'c/:token', to: 'public/campaign_clicks#show', as: :public_campaign_click
  # Campaña con IA — los botones del correo de Generar citas (TrackingCampaigns::EmailChoices): agendar, dudas, no
  get  'respuesta/:choice/:token', to: 'public/campaign_choices#show', as: :public_campaign_choice, constraints: { choice: /agendar|dudas|no/ }
  post 'respuesta/:choice/:token', to: 'public/campaign_choices#create', constraints: { choice: /agendar|dudas|no/ }
  # Campaña con IA — Encuesta por correo (TrackingCampaigns::SurveyLink): GET las preguntas, POST las guarda
  # Liga de prueba de un agente (2026-12-18): el prospecto platica con el agente sin canal (Public::AgentDemosController)
  get  'prueba/:token', to: 'public/agent_demos#show', as: :public_agent_demo
  post 'prueba/:token/platica', to: 'public/agent_demos#start'
  post 'prueba/:token/mensajes', to: 'public/agent_demos#say'
  get  'prueba/:token/mensajes', to: 'public/agent_demos#poll'
  post 'prueba/:token/datos', to: 'public/agent_demos#visitor'
  # Plan-Agenda-Citas (Agenda avanzada) — la página pública de reservas de un tipo de cita
  get  'reservar/:token', to: 'public/bookings#show', as: :public_booking
  post 'reservar/:token', to: 'public/bookings#create'
  post 'reservar/:token/espera', to: 'public/bookings#waitlist'
  # Plan-Encuestas — donde el cliente contesta (su liga, la liga general / QR y el referido de un promotor)
  get  'opinion/e/:public_token', to: 'public/surveys#general', as: :public_survey_general
  post 'opinion/e/:public_token', to: 'public/surveys#answer_general'
  get  'opinion/r/:token', to: 'public/surveys#referral', as: :public_survey_referral
  post 'opinion/r/:token', to: 'public/surveys#refer'
  get  'opinion/:token', to: 'public/surveys#show', as: :public_survey
  post 'opinion/:token', to: 'public/surveys#create'
  get  'encuesta/:token', to: 'public/campaign_surveys#show', as: :public_campaign_survey
  post 'encuesta/:token', to: 'public/campaign_surveys#create'

  # Plan-Trabajo-Campo R5 — portal del cliente de su orden y visita del técnico externo.
  get  'servicio/:token', to: 'public/service_portals#show', as: :public_service_portal
  # Portal del cliente — sus casos y proyectos y las tareas que le tocan (tareas con el cliente)
  get  'cliente/:token',                 to: 'public/client_portals#show',   as: :public_client_portal
  post 'cliente/:token/quien',           to: 'public/client_portals#person', as: :public_client_portal_person
  post 'cliente/:token/tareas/:task_id', to: 'public/client_portals#task',   as: :public_client_portal_task
  post 'cliente/:token/lectura/:asset_id', to: 'public/client_portals#reading', as: :public_client_portal_reading # Plan-Servicio-Taller-Equipos T6
  post 'cliente/:token/solicitud', to: 'public/client_portals#request_case', as: :public_client_portal_request # Ajustes › Portales
  post 'cliente/:token/pagos/:payment_id', to: 'public/client_portals#payment', as: :public_client_portal_payment # Plan-Organizador-Sectores F2
  post 'cliente/:token/documentos', to: 'public/client_portals#document', as: :public_client_portal_document # Expediente del cliente
  get 'cliente/:token/documentos/:file_id', to: 'public/client_portals#document_file', as: :public_client_portal_document_file # Drive
  post 'servicio/:token/visita',     to: 'public/service_portals#visit', as: :public_service_portal_visit
  post 'servicio/:token/calificar',  to: 'public/service_portals#rate',  as: :public_service_portal_rate
  # Venta en ruta: la liga del chofer (sin usuario) para marcar entregas y cobros
  # La liga fija del chofer: funciona sin señal (guarda su reparto en el celular y manda lo marcado después)
  get  'chofer/sw.js',             to: 'public/drivers#service_worker', as: :public_driver_sw
  get  'chofer/:token',            to: 'public/drivers#show',  as: :public_driver
  get  'chofer/:token/datos',      to: 'public/drivers#data',  as: :public_driver_data
  post 'chofer/:token/enviar',     to: 'public/drivers#sync',  as: :public_driver_sync
  get  'reparto/:token', to: 'public/delivery_runs#show', as: :public_delivery_run
  post 'reparto/:token/entregas/:stop_id', to: 'public/delivery_runs#update', as: :public_delivery_run_stop
  get  'tecnico/:token',             to: 'public/external_visits#show',   as: :public_external_visit
  post 'tecnico/:token/llegue',      to: 'public/external_visits#arrive', as: :public_external_visit_arrive
  post 'tecnico/:token/nota',        to: 'public/external_visits#log',    as: :public_external_visit_log
  post 'tecnico/:token/termine',     to: 'public/external_visits#finish', as: :public_external_visit_finish

  get  'portal/:slug/new',     to: 'public/case_portal#new',    as: :new_case_portal_ticket
  post 'portal/:slug/tickets', to: 'public/case_portal#create', as: :case_portal_tickets
  get  'portal/:slug/status',  to: 'public/case_portal#status', as: :case_portal_status

  # ----------------------------------------------------------------------
  # Used in mailer templates
  resource :app, only: [:index] do
    resources :accounts do
      resources :conversations, only: [:show]
    end
  end

  # ----------------------------------------------------------------------
  # Routes for channel integrations
  mount Facebook::Messenger::Server, at: 'bot'
  get 'webhooks/twitter', to: 'api/v1/webhooks#twitter_crc'
  post 'webhooks/twitter', to: 'api/v1/webhooks#twitter_events'
  post 'webhooks/line/:line_channel_id', to: 'webhooks/line#process_payload'
  post 'webhooks/telegram/:bot_token', to: 'webhooks/telegram#process_payload'
  post 'webhooks/sms/:phone_number', to: 'webhooks/sms#process_payload'
  get 'webhooks/whatsapp/:phone_number', to: 'webhooks/whatsapp#verify'
  post 'webhooks/whatsapp/:phone_number', to: 'webhooks/whatsapp#process_payload'
  get 'webhooks/instagram', to: 'webhooks/instagram#verify'
  post 'webhooks/instagram', to: 'webhooks/instagram#events'
  # TikTok no hace handshake de verificación: firma cada petición, así que solo hay POST.
  post 'webhooks/tiktok', to: 'webhooks/tiktok#events'
  get 'tiktok/callback', to: 'tiktok/callbacks#show'
  namespace :twitter do
    resource :callback, only: [:show]
  end

  namespace :twilio do
    resources :callback, only: [:create]
    resources :delivery_status, only: [:create]
  end

  get 'instagram/callback', to: 'instagram/callbacks#show'
  get 'microsoft/callback', to: 'microsoft/callbacks#show'
  get 'google/callback', to: 'google/callbacks#show'
  get 'google_calendar/callback', to: 'google_calendar_callback#show'
  # @tickets_cases F7 — receptor del push de Google Calendar. Público a propósito
  # (Google no manda credenciales): el ping se autentica con X-Goog-Channel-Token.
  post 'google_calendar/notifications', to: 'google_calendar_notifications#create'

  # ----------------------------------------------------------------------
  # Routes for external service verifications
  get 'apple-app-site-association' => 'apple_app#site_association'
  get '.well-known/assetlinks.json' => 'android_app#assetlinks'
  get '.well-known/microsoft-identity-association.json' => 'microsoft#identity_association'

  # ----------------------------------------------------------------------
  # Internal Monitoring Routes
  require 'sidekiq/web'
  require 'sidekiq/cron/web'

  devise_for :super_admins, path: 'super_admin', controllers: { sessions: 'super_admin/devise/sessions' }
  devise_scope :super_admin do
    get 'super_admin/logout', to: 'super_admin/devise/sessions#destroy'
    namespace :super_admin do
      root to: 'dashboard#index'

      resource :app_config, only: [:show, :create]

      # order of resources affect the order of sidebar navigation in super admin
      resources :accounts, only: [:index, :new, :create, :show, :edit, :update, :destroy] do
        post :seed, on: :member
        post :reset_cache, on: :member
        post :set_module, on: :member # Módulos de Kontrolya
        post :module_code, on: :member
        post :set_capability, on: :member # una parte suelta de un módulo (el cliente solo ve módulos)
        post :set_ai_trial, on: :member # Dali incluido: hasta cuándo usa la llave de Kontrolya
        post :allow_ai_trial, on: :member # IA de cortesía: permitir otra (2026-12-16)
      end
      resources :users, only: [:index, :new, :create, :show, :edit, :update, :destroy] do
        delete :avatar, on: :member, action: :destroy_avatar
      end
      # Planes de licencia (2026-12-16): catálogo; nunca se borran, se descontinúan
      resources :license_plans, only: [:index, :new, :create, :show, :edit, :update] do
        member do
          post :duplicate
          post :discontinue
          post :resume
        end
      end

      resources :access_tokens, only: [:index, :show]
      resources :response_sources, only: [:index, :show, :new, :create, :edit, :update, :destroy] do
        get :chat, on: :member
        post :chat, on: :member, action: :process_chat
      end
      resources :response_documents, only: [:index, :show, :new, :create, :edit, :update, :destroy]
      resources :responses, only: [:index, :show, :new, :create, :edit, :update, :destroy]
      resources :installation_configs, only: [:index, :new, :create, :show, :edit, :update]
      resources :agent_bots, only: [:index, :new, :create, :show, :edit, :update] do
        delete :avatar, on: :member, action: :destroy_avatar
      end
      resources :platform_apps, only: [:index, :new, :create, :show, :edit, :update]
      resource :instance_status, only: [:show]
      # Asistente (Dali) — preguntas que no supo contestar, de todas las empresas
      resources :assistant_guide_gaps, only: [:index, :update]
      resources :motor2_reports, only: [:index, :update] # Motor 2.0: lo que el entrenador no pudo corregir
      resources :crm_builder_reports, only: [:index] # Constructor: lo que piden y no tenemos

      resource :settings, only: [:show] do
        get :refresh, on: :collection
      end

      # resources that doesn't appear in primary navigation in super admin
      resources :account_users, only: [:new, :create, :destroy]
    end
    authenticated :super_admin do
      mount Sidekiq::Web => '/monitoring/sidekiq'
    end
  end

  namespace :installation do
    get 'onboarding', to: 'onboarding#index'
    post 'onboarding', to: 'onboarding#create'
  end

  # ---------------------------------------------------------------------
  # Routes for swagger docs
  get '/apidocs/*path', to: 'swagger#respond'
  get '/apidocs', to: 'swagger#respond'

  # ----------------------------------------------------------------------
  # Routes for testing
  resources :widget_tests, only: [:index] unless Rails.env.production?

  # Proyecto: DEV0001
  namespace :api do
    namespace :v1 do
      resources :accounts do
        scope module: :accounts do
          # Ruta para todos los mensajes programados de una cuenta
          resources :scheduled_messages, only: [:index]

          # Rutas para mensajes programados dentro de una conversación
          resources :conversations do
            resources :scheduled_messages, only: [:index, :create]
          end

          # Rutas para operaciones individuales de mensajes programados (show, update, destroy)
          # Estas rutas son "shallow" para no necesitar el conversation_id en estas operaciones
          resources :scheduled_messages, only: [:show, :update, :destroy]
        end
      end
    end
  end

  # KANBAN0725
  namespace :conversations do
    resources :kanban, only: [:index] do
      collection do
        get :filter_by_kanban_type
        get :filter_by_kanban_process
        get :filter_by_both_kanban
      end
    end
  end
  # KANBAN0725
end
