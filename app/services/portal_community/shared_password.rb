# Escribió una contraseña en el chat (docs/dali_terceros_y_correo_plan.md C2): que la cambie lo dice siempre el sistema; al modelo se le olvidaba.
#   PortalCommunity::SharedPassword.notice(lo que escribió, lo que se le va a contestar) → el aviso, o nil
module PortalCommunity::SharedPassword
  # Lo que sigue a «contraseña» con algún número: «la contraseña es incorrecta» o «de 8 caracteres» no son una.
  WRITTEN = /\b(?:contrase[ñn]a|password|mi\s+clave|pass)\b["»']?(?:\s+(?:de|del|para)\s+\S+)?\s*(?:es|:|=)?\s*["«']?(?=[^\s"»']*\d)[^\s"»']{6,}/i
  SAID = /\bc[aá]mbi(?:a|ala|es|arla?|e|ela)\b[^.\n]{0,60}(?:contrase[ñn]a|chat|\bya\b)|contrase[ñn]a[^.\n]{0,80}\bc[aá]mb(?:ia|iala|iarla)\b/i

  module_function

  def notice(text, answer)
    I18n.t('portal_community.chat.shared_password') if WRITTEN.match?(text.to_s) && !SAID.match?(answer.to_s)
  end
end
