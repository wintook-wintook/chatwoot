# frozen_string_literal: true

# Asistente (Dali) — expediente del cliente (2026-12-10). Lo que hacen vive en Assistant::ClientFileTools.
module Assistant::ClientFileToolDefinitions
  D = Assistant::ToolDefinitions

  ALL = [
    D.fn('client_files', 'Archivos del expediente de un cliente (pestaña «Archivos»): lo que mandó por sus conversaciones o su ' \
                         'portal, lo de la orden, reportes, pagos y lo subido. «¿Qué archivos mandó Acme?», «busca el contrato de…». ' \
                         'Da uno: contact_id, organization_id o case_id (búscalo antes con search).',
         { contact_id: D.int('Id del contacto'), organization_id: D.int('Id de la organización'), case_id: D.int('Id del caso'),
           category: D.str('Categoría (Contrato, Factura…), opcional'), query: D.str('Parte del nombre del archivo, opcional'),
           from: { type: 'string', enum: %w[client team], description: 'client = lo que mandó el cliente; team = nosotros' },
           days: D.int('Solo los de los últimos N días, opcional') }),
    D.fn('propose_send_client_file', 'Propone mandarle al cliente un archivo de su expediente (file_id de client_files) por su ' \
                                     'conversación más reciente (o la que digas). Requiere confirmación.',
         { file_id: D.int('Id del archivo (de client_files)'), conversation_id: D.int('Número de la conversación, opcional'),
           message: D.str('Texto que acompaña el archivo, corto') }, %w[file_id]),
    D.fn('propose_add_client_link', 'Propone agregar una liga al expediente de un cliente (un Google Doc, Sheet, archivo de ' \
                                    'Drive o cualquier página que dio el usuario). Da uno: contact_id, organization_id o case_id ' \
                                    '(búscalo antes con search). Requiere confirmación.',
         { url: D.str('La liga completa (http… o https…) tal como la dio el usuario'), name: D.str('Nombre corto, opcional'),
           contact_id: D.int('Id del contacto'), organization_id: D.int('Id de la organización'), case_id: D.int('Id del caso'),
           category: D.str('Categoría (Contrato, Factura…), opcional') }, %w[url]),
    D.fn('propose_create_client_doc', 'Propone crear un Google Doc, hoja de cálculo o presentación vacío en el Drive de la empresa, ' \
                                      'en la carpeta del cliente o de su caso, y dejarlo en su expediente («créale una hoja de ' \
                                      'cálculo al caso de…»). Necesita el Drive conectado. Da uno: contact_id, organization_id o ' \
                                      'case_id (búscalo antes con search). Requiere confirmación.',
         { kind: { type: 'string', enum: %w[document spreadsheet presentation],
                   description: 'document = documento; spreadsheet = hoja de cálculo; presentation = presentación' },
           name: D.str('Nombre del archivo, opcional'), contact_id: D.int('Id del contacto'),
           organization_id: D.int('Id de la organización'), case_id: D.int('Id del caso'),
           category: D.str('Categoría (Contrato, Factura…), opcional') }, %w[kind])
  ].freeze
end
